local util = require("rc.lsp.util")

---@type vim.lsp.Config
return {
  cmd = util.node_cmd("vscode-html-language-server", { "--stdio" }),
  filetypes = { "html" },
  root_markers = { "package.json", ".git" },
  settings = {},
  init_options = {
    provideFormatter = true,
    embeddedLanguages = { css = true, javascript = true },
    configurationSection = { "html", "css", "javascript" },
  },
}
