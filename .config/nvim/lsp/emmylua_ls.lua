local root_markers1 = {
  ".emmyrc.json",
  ".emmyrc.lua",
  ".luarc.json",
  ".luarc.jsonc",
}
local root_markers2 = {
  ".luacheckrc",
  ".stylua.toml",
  "stylua.toml",
  "selene.toml",
  "selene.yml",
}

local library = {}
local lspconfig_types = vim.fs.joinpath(vim.fn.stdpath("data"), "lazy", "nvim-lspconfig", "lua", "lspconfig")
if vim.uv.fs_stat(lspconfig_types) then
  library[#library + 1] = lspconfig_types
end

---@type vim.lsp.Config
return {
  cmd = { "emmylua_ls" },
  filetypes = { "lua" },
  root_markers = { root_markers1, root_markers2, { ".git" } },
  workspace_required = false,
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
    -- Disable default `emmylua` table so emmylua_ls reads `Lua`,
    -- which lazydev.nvim populates dynamically (VIMRUNTIME, plugins, vima, etc.).
    emmylua = vim.NIL,
    Lua = {
      codeLens = { enable = true },
      hint = { enable = true },
      runtime = { version = "LuaJIT" },
      diagnostics = { globals = { "vim" } },
      workspace = {
        library = library,
      },
    },
  },
}
