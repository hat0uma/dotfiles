local util = require("rc.lsp.util")

---@type vim.lsp.Config
return {
  cmd = util.node_cmd("biome", { "lsp-proxy" }),
  filetypes = {
    "astro",
    "css",
    "graphql",
    "html",
    "javascript",
    "javascriptreact",
    "json",
    "jsonc",
    "markdown",
    "svelte",
    "typescript",
    "typescriptreact",
    "vue",
    "yaml",
  },
  workspace_required = true,
  root_dir = function(bufnr, on_dir)
    local lock_markers = {
      "package-lock.json",
      "yarn.lock",
      "pnpm-lock.yaml",
      "bun.lockb",
      "bun.lock",
      "deno.lock",
    }
    local biome_config_files = { "biome.json", "biome.jsonc", ".biome.json", ".biome.jsonc" }
    local project_root = vim.fs.root(bufnr, { lock_markers, biome_config_files, { ".git" } }) or vim.fn.getcwd()

    local filename = vim.api.nvim_buf_get_name(bufnr)
    local config_files = util.insert_package_json(biome_config_files, "biomejs", filename)
    local is_using_biome = vim.fs.find(config_files, {
      path = filename,
      type = "file",
      limit = 1,
      upward = true,
      stop = vim.fs.dirname(project_root),
    })[1]
    if not is_using_biome then
      return
    end
    on_dir(project_root)
  end,
}
