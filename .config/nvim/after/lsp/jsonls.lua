---@type vim.lsp.Config
return {
  filetypes = { "json", "jsonc" },
  single_file_support = true,
  root_dir = nil,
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
