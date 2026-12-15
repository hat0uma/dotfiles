---@type vim.lsp.Config
return {
  -- cmd = { vim.fn.expand "~/go/bin/gopls" },
  settings = {
    gopls = {
      -- use from golangci-lint
      staticcheck = false,
    },
  },
}
