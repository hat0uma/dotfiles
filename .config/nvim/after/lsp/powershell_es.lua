---@type vim.lsp.Config
return {
  filetypes = { "ps1" },
  on_attach = function(client, bufnr)
    client.server_capabilities.semanticTokensProvider = nil
  end,
  bundle_path = vim.fs.joinpath(
    vim.fn.stdpath("data"),
    "mason/packages/powershell-editor-services"
    -- "/PowerShellEditorServices"
  ),
  -- shell = "powershell.exe",
}
