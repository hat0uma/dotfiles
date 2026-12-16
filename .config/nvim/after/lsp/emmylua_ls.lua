---@type vim.lsp.Config
return {
  filetypes = { "lua" },
  on_init = function(client)
    -- If the workspace has its own emmylua_ls/lua_ls config file, defer to it.
    if client.workspace_folders then
      local path = client.workspace_folders[1].name
      if
        path ~= vim.fn.stdpath("config")
        and (vim.uv.fs_stat(path .. "/.emmyrc.json") or vim.uv.fs_stat(path .. "/.luarc.json"))
      then
        client.config.settings = {}
      end
    end
  end,
  settings = {
    -- Disable nvim-lspconfig's default `emmylua` table so emmylua_ls reads `Lua`,
    -- which lazydev.nvim populates dynamically (VIMRUNTIME, plugins, vima, etc.).
    emmylua = vim.NIL,
    Lua = {
      codeLens = { enable = true },
      hint = { enable = true },
      runtime = { version = "LuaJIT" },
      diagnostics = { globals = { "vim" } },
      workspace = {
        library = {
          -- For LSP Settings Type Annotations: https://github.com/neovim/nvim-lspconfig#lsp-settings-type-annotations
          vim.api.nvim_get_runtime_file("lua/lspconfig", false)[1],
        },
      },
    },
  },
}
