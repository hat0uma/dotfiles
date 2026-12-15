---@type vim.lsp.Config
return {
  filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
  cmd = { "clangd", "--background-index", "--clang-tidy" },
  capabilities = {
    offsetEncoding = "utf-16",
  },
}
