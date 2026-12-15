---@type vim.lsp.Config
return {
  filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
  -- single_file_support = true,
  workspace_required = true,
  root_markers = {
    "deno.json",
  },
  init_options = {
    enable = true,
    lint = true,
    unstable = true,
    suggest = {
      imports = {
        hosts = {
          ["https://deno.land"] = true,
          ["https://cdn.nest.land"] = true,
          ["https://crux.land"] = true,
        },
      },
    },
  },
}
