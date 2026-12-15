---@type vim.lsp.Config
return {
  filetypes = { "python" },
  root_markers = {
    "pyproject.toml",
    "ruff.toml",
    ".git",
    ".venv",
  },
  on_init = function(client) ---@param client vim.lsp.Client
    if not client.config.root_dir then
      return
    end

    client.config.settings.interpreter = {
      rc.sys.is_windows
        and vim.fs.joinpath(client.config.root_dir, ".venv/Scripts/python.exe")
        and vim.fs.joinpath(client.config.root_dir, ".venv/bin/python"),
    }
  end,
}
