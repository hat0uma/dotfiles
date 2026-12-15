---@type vim.lsp.Config
return {
  filetypes = { "python" },
  on_init = function(client) ---@param client vim.lsp.Client
    if not client.config.root_dir then
      return
    end

    local venv = vim.fs.joinpath(client.config.root_dir, ".venv")
    if vim.uv.fs_access(venv, "R") then
      client.config.settings.venv = venv
      client.config.settings.python.pythonPath =
        vim.fs.joinpath(venv, rc.sys.is_windows and "Scripts/python.exe" or "bin/python")
    end
  end,
  root_markers = {
    ".venv",
    "pyproject.toml",
    "setup.py",
    "setup.cfg",
    "requirements.txt",
    "Pipfile",
    "pyrightconfig.json",
    ".git",
  },
}
