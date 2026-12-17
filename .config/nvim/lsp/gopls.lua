local mod_cache = nil
local std_lib = nil

local function identify_go_dir(envvar_id, subdir, on_complete)
  vim.system({ "go", "env", envvar_id }, { text = true }, function(output)
    local res = vim.trim(output.stdout or "")
    if output.code == 0 and res ~= "" then
      if subdir and subdir ~= "" then
        res = res .. subdir
      end
      on_complete(res)
    else
      on_complete(nil)
    end
  end)
end

local function get_root_dir(fname)
  if mod_cache and fname:sub(1, #mod_cache) == mod_cache then
    local clients = vim.lsp.get_clients({ name = "gopls" })
    if #clients > 0 then
      return clients[#clients].config.root_dir
    end
  end
  if std_lib and fname:sub(1, #std_lib) == std_lib then
    local clients = vim.lsp.get_clients({ name = "gopls" })
    if #clients > 0 then
      return clients[#clients].config.root_dir
    end
  end
  return vim.fs.root(fname, "go.work") or vim.fs.root(fname, "go.mod") or vim.fs.root(fname, ".git")
end

---@type vim.lsp.Config
return {
  cmd = { "gopls" },
  filetypes = { "go", "gomod", "gowork", "gotmpl" },
  root_dir = function(bufnr, on_dir)
    local fname = vim.api.nvim_buf_get_name(bufnr)
    if not mod_cache then
      identify_go_dir("GOMODCACHE", nil, function(dir)
        if dir then
          mod_cache = dir
        end
      end)
    end
    if not std_lib then
      identify_go_dir("GOROOT", "/src", function(dir)
        if dir then
          std_lib = dir
        end
      end)
    end
    on_dir(get_root_dir(fname))
  end,
  settings = {
    gopls = {
      semanticTokens = true,
      -- use from golangci-lint
      staticcheck = false,
    },
  },
}
