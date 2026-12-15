---@type vim.lsp.Config
return {
  filetypes = { "cs" },
  offset_encoding = "utf-16",
  cmd = {
    "Microsoft.CodeAnalysis.LanguageServer",
    "--stdio",
    "--logLevel",
    "Information",
    "--extensionLogDirectory",
    vim.fn.stdpath("cache"),
  },
}
