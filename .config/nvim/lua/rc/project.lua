local M = {}

local api = vim.api
local uv = vim.uv

local PATTERNS = { ".git", ".svn" }
local is_windows = uv.os_uname().sysname:match("Windows") ~= nil
local buf_roots = {} ---@type table<integer, string|false>

---@param path string
---@return string
local function normalize(path)
  local p = vim.fs.normalize(path):gsub("/+$", "")
  return is_windows and p:lower() or p
end

---@param buf integer
---@return string?
local function find_root(buf)
  if not api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
    return nil
  end
  local name = api.nvim_buf_get_name(buf)
  if name == "" or name:match("^[%a][%w+.-]*://") then
    return nil
  end

  local cached = buf_roots[buf]
  if cached ~= nil then
    return cached or nil
  end

  local root = vim.fs.root(buf, PATTERNS)
  if not root and package.loaded["vim.lsp"] then
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
      local dir = client.config and client.config.root_dir
      if type(dir) == "string" and dir ~= "" then
        root = dir
        break
      end
    end
  end

  buf_roots[buf] = root or false
  return root
end

---@param buf? integer
---@return string?
function M.chdir(buf)
  buf = buf or api.nvim_get_current_buf()
  local root = find_root(buf)
  if not root then
    return nil
  end
  local cwd = uv.cwd()
  if cwd and normalize(cwd) == normalize(root) then
    return root
  end
  if pcall(vim.cmd.cd, root) then
    return root
  end
  return nil
end

function M.setup()
  local group = api.nvim_create_augroup("rc.project", { clear = true })

  api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function(ev)
      M.chdir(ev.buf)
    end,
  })

  api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(ev)
      if buf_roots[ev.buf] == false then
        buf_roots[ev.buf] = nil
      end
      if ev.buf == api.nvim_get_current_buf() then
        M.chdir(ev.buf)
      end
    end,
  })

  api.nvim_create_autocmd({ "BufFilePost", "BufDelete", "BufWipeout" }, {
    group = group,
    callback = function(ev)
      buf_roots[ev.buf] = nil
    end,
  })

  api.nvim_create_user_command("ProjectRoot", function()
    buf_roots[api.nvim_get_current_buf()] = nil
    M.chdir()
  end, { desc = "Change cwd to project root" })
end

return M
