local M = {}

--- Start a node_modules/.bin server if present in root_dir, otherwise fall back to PATH.
---@param bin string
---@param args string[]
---@return fun(dispatchers: vim.lsp.rpc.Dispatchers, config: vim.lsp.ClientConfig): vim.lsp.rpc.PublicClient
function M.node_cmd(bin, args)
  return function(dispatchers, config)
    local cmd = bin
    if config and config.root_dir then
      local local_cmd = vim.fs.joinpath(config.root_dir, "node_modules/.bin", bin)
      if vim.fn.executable(local_cmd) == 1 then
        cmd = local_cmd
      end
    end
    local argv = { cmd }
    vim.list_extend(argv, args)
    return vim.lsp.rpc.start(argv, dispatchers)
  end
end

--- Add "package.json" to `root_files` if the nearest package.json declares `field`.
---@param root_files string[]
---@param field string
---@param fname? string
---@return string[]
function M.insert_package_json(root_files, field, fname)
  local path = fname and vim.fs.dirname(fname) or vim.uv.cwd()
  local pkg = vim.fs.find("package.json", { path = path, upward = true, type = "file" })[1]
  if not pkg then
    return root_files
  end
  local f = io.open(pkg, "r")
  if not f then
    return root_files
  end
  local content = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, content)
  if ok and type(data) == "table" and data[field] ~= nil then
    local out = vim.list_extend({}, root_files)
    out[#out + 1] = "package.json"
    return out
  end
  return root_files
end

--- Locate TypeScript's `lib` directory under `root_dir`/node_modules.
---@param root_dir? string
---@return string
function M.get_typescript_server_path(root_dir)
  if not root_dir or root_dir == "" then
    return ""
  end
  local found = vim.fs.find("node_modules/typescript/lib", { path = root_dir, upward = true, type = "directory" })[1]
  return found or ""
end

return M
