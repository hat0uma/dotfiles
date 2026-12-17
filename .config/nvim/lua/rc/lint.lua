local M = {}

local api = vim.api

---@type table<string, integer>
local namespaces = {}

---@type table<integer, table<string, vim.SystemObj>>
local running = {}

---@type table<string, true>
local missing_bins = {}

---@type string[]?
local golangci_args_cache = nil

local function get_ns(name)
  local ns = namespaces[name]
  if not ns then
    ns = api.nvim_create_namespace("rc.lint." .. name)
    namespaces[name] = ns
  end
  return ns
end

local function cancel(buf, name)
  local per_buf = running[buf]
  if not per_buf then
    return
  end
  local obj = per_buf[name]
  if obj then
    per_buf[name] = nil
    pcall(obj.kill, obj, 15)
  end
end

---@type table<integer, table<string, integer>>
local seqs = {}

local function next_seq(buf, name)
  seqs[buf] = seqs[buf] or {}
  local n = (seqs[buf][name] or 0) + 1
  seqs[buf][name] = n
  return n
end

local function cancel_all(buf)
  local per_buf = running[buf]
  if per_buf then
    for name in pairs(per_buf) do
      cancel(buf, name)
    end
    running[buf] = nil
  end
  seqs[buf] = nil
end

local function run_cmd(buf, name, cmd, opts, parse)
  local bin = cmd[1]
  if missing_bins[bin] then
    return
  end
  cancel(buf, name)
  local seq = next_seq(buf, name)
  local ok, obj = pcall(vim.system, cmd, opts, function(res)
    vim.schedule(function()
      if running[buf] and running[buf][name] == obj then
        running[buf][name] = nil
      end
      if not api.nvim_buf_is_valid(buf) then
        return
      end
      if not seqs[buf] or seqs[buf][name] ~= seq then
        return
      end
      local diags = parse(res)
      if diags then
        vim.diagnostic.set(get_ns(name), buf, diags)
      end
    end)
  end)
  if ok and obj then
    running[buf] = running[buf] or {}
    running[buf][name] = obj
  else
    missing_bins[bin] = true
  end
end

local function run_selene(buf)
  if missing_bins["selene"] then
    return
  end
  local root = vim.fs.root(buf, { "selene.toml", ".selene.toml" })
  if not root then
    return
  end

  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local stdin = table.concat(lines, "\n") .. "\n"

  run_cmd(buf, "selene", { "selene", "--display-style=json2", "--no-summary", "-" }, {
    cwd = root,
    stdin = stdin,
    text = true,
  }, function(res)
    if res.code > 3 or not res.stdout then
      return nil
    end
    local sev = vim.diagnostic.severity
    local diags = {}
    for line in vim.gsplit(res.stdout, "\n", { plain = true, trimempty = true }) do
      local ok, item = pcall(vim.json.decode, line)
      if ok and type(item) == "table" and item.type == "Diagnostic" and item.primary_label and item.primary_label.span then
        local span = item.primary_label.span
        local msg = item.message or ""
        if type(item.notes) == "table" and #item.notes > 0 then
          msg = msg .. "\n" .. table.concat(item.notes, "\n")
        end
        diags[#diags + 1] = {
          lnum = span.start_line or 0,
          col = span.start_column or 0,
          end_lnum = span.end_line or span.start_line or 0,
          end_col = span.end_column or span.start_column or 0,
          severity = item.severity == "Error" and sev.ERROR or sev.WARN,
          source = "selene",
          code = item.code,
          message = msg,
        }
      end
    end
    return diags
  end)
end

local function normalize_path(path)
  local p = vim.fs.normalize(path)
  return rc.sys.is_windows and p:lower() or p
end

local function resolve_golangci_args(cb)
  if golangci_args_cache then
    cb(golangci_args_cache)
    return
  end
  if missing_bins["golangci-lint"] then
    return
  end
  local ok = pcall(vim.system, { "golangci-lint", "version" }, { text = true }, function(res)
    local ver = res.stdout or ""
    if ver:match("version v?2%.0%.") then
      golangci_args_cache = { "run", "--fix=false", "--show-stats=false", "--output.json.path=stdout" }
    elseif ver:match("version v?2") then
      golangci_args_cache = { "run", "--fix=false", "--show-stats=false", "--output.json.path=stdout", "--path-mode=abs" }
    else
      golangci_args_cache = { "run", "--fix=false", "--out-format=json" }
    end
    vim.schedule(function()
      cb(golangci_args_cache)
    end)
  end)
  if not ok then
    missing_bins["golangci-lint"] = true
  end
end

local function run_golangci(buf)
  if missing_bins["golangci-lint"] then
    return
  end
  local fname = api.nvim_buf_get_name(buf)
  if fname == "" then
    return
  end
  local root = vim.fs.root(buf, { "go.mod" })
  if not root then
    return
  end

  local target = normalize_path(fname)
  local pkg_dir = vim.fs.dirname(fname)

  resolve_golangci_args(function(base_args)
    if not api.nvim_buf_is_valid(buf) then
      return
    end
    local cmd = { "golangci-lint" }
    vim.list_extend(cmd, base_args)
    cmd[#cmd + 1] = pkg_dir

    run_cmd(buf, "golangci-lint", cmd, { cwd = root, text = true }, function(res)
      if res.code > 2 or not res.stdout or res.stdout == "" then
        return nil
      end
      local ok, data = pcall(vim.json.decode, res.stdout)
      if not ok or type(data) ~= "table" or type(data.Issues) ~= "table" then
        return nil
      end
      local sev = vim.diagnostic.severity
      local diags = {}
      for _, issue in ipairs(data.Issues) do
        local pos = issue.Pos
        if type(pos) == "table" and type(pos.Filename) == "string" then
          local file = pos.Filename
          local is_abs = file:match("^%a:[/\\]") or file:sub(1, 1) == "/"
          local full = normalize_path(is_abs and file or vim.fs.joinpath(root, file))
          if full == target then
            diags[#diags + 1] = {
              lnum = math.max((pos.Line or 1) - 1, 0),
              col = math.max((pos.Column or 1) - 1, 0),
              severity = sev.WARN,
              source = issue.FromLinter and ("golangci-lint: " .. issue.FromLinter) or "golangci-lint",
              message = issue.Text or "",
            }
          end
        end
      end
      return diags
    end)
  end)
end

local linters_by_ft = {
  lua = { events = { "BufWritePost", "InsertLeave" }, run = run_selene },
  go = { events = { "BufWritePost" }, run = run_golangci },
}

local attached_bufs = {} ---@type table<integer, true>

---@param buf integer
---@param ft string
function M.attach(buf, ft)
  local linter = linters_by_ft[ft]
  if not linter or attached_bufs[buf] then
    return
  end
  if vim.bo[buf].buftype ~= "" then
    return
  end
  attached_bufs[buf] = true

  local group = api.nvim_create_augroup("rc.lint.buf." .. buf, { clear = true })
  api.nvim_create_autocmd(linter.events, {
    group = group,
    buffer = buf,
    callback = function()
      linter.run(buf)
    end,
  })
  api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
    group = group,
    buffer = buf,
    once = true,
    callback = function()
      attached_bufs[buf] = nil
      cancel_all(buf)
    end,
  })

  linter.run(buf)
end

return M
