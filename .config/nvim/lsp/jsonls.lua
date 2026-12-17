local util = require("rc.lsp.util")

---@type vim.lsp.Config
return {
  cmd = util.node_cmd("vscode-json-language-server", { "--stdio" }),
  filetypes = { "json", "jsonc" },
  single_file_support = true,
  root_dir = nil,
  init_options = {
    provideFormatter = true,
  },
  before_init = function(_, config)
    config.settings.json.schemas = require("schemastore").json.schemas()
  end,
  settings = {
    json = {
      validate = { enable = true },
      format = {
        enable = true,
        keepLines = true,
      },
    },
  },
}
