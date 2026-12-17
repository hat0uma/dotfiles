---@type vim.lsp.Config
return {
  cmd = { "ruff", "server" },
  filetypes = { "python" },
  root_markers = {
    "pyproject.toml",
    "ruff.toml",
    ".ruff.toml",
    ".git",
    ".venv",
  },
  settings = {},
  on_init = function(client)
    if not client.config.root_dir then
      return
    end
    local py = vim.fs.joinpath(client.config.root_dir, rc.sys.is_windows and ".venv/Scripts/python.exe" or ".venv/bin/python")
    if vim.uv.fs_access(py, "R") then
      client.config.settings.interpreter = { py }
    end
  end,
}
