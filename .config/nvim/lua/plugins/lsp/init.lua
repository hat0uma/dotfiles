local capabilities -- set when nvim-lspconfig loads

local function server_opts(name)
  local servers = require("plugins.lsp.server").configurations
  return vim.tbl_deep_extend("force", { capabilities = capabilities }, servers[name])
end

--- Enable the servers whose `filetypes` (lua/plugins/lsp/server.lua) cover
--- `ft`, the first time such a buffer appears. Enabling every server up front
--- loaded nvim-lspconfig and resolved all configs on each startup.
--- gopls is set up by go.nvim.
local enabled = {} ---@type table<string, true>

---@param filetypes string[]
---@param ft string a filetype, possibly compound ("cpp.doxygen")
local function covers(filetypes, ft)
  if vim.list_contains(filetypes, ft) then
    return true
  end
  for part in vim.gsplit(ft, ".", { plain = true }) do
    if vim.list_contains(filetypes, part) then
      return true
    end
  end
  return false
end

local function enable_for(ft)
  if ft == "" then
    return
  end
  local names = {}
  for name, opts in pairs(require("plugins.lsp.server").configurations) do
    if not enabled[name] and name ~= "gopls" and covers(opts.filetypes or {}, ft) then
      names[#names + 1] = name
    end
  end
  if #names == 0 then
    return
  end
  require("lazy").load({ plugins = { "nvim-lspconfig" } })
  for _, name in ipairs(names) do
    enabled[name] = true
    vim.lsp.config(name, server_opts(name))
  end
  -- After VimEnter this also runs FileType for the buffers already open.
  vim.lsp.enable(names)
end

return {
  {
    "p00f/clangd_extensions.nvim",
    ft = { "c", "cpp", "objc", "objcpp", "cuda" },
    dependencies = { "neovim/nvim-lspconfig" },
    cond = not vim.g.vscode,
    opts = {},
  },
  "Hoffs/omnisharp-extended-lsp.nvim",
  "b0o/schemastore.nvim",
  {
    "pmizio/typescript-tools.nvim",
    ft = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
    dependencies = { "neovim/nvim-lspconfig", "nvim-lua/plenary.nvim" },
    cond = not vim.g.vscode,
    config = function()
      require("typescript-tools").setup({
        config = {
          root_dir = require("lspconfig").util.root_pattern({ "tsconfig.json", "package.json" }),
        },
      })
    end,
  },
  {
    "williamboman/mason.nvim",
    init = function()
      local root = vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
      local bin = vim.fs.joinpath(root, "bin")
      if vim.fn.isdirectory(bin) == 0 then
        return
      end

      -- typescript-tools also uses MASON to find the bundled tsserver.js.
      vim.env.MASON = root
      local sep = rc.sys.is_windows and ";" or ":"
      local path = vim.env.PATH or ""
      local function normalize(entry)
        entry = entry:gsub("[/\\]+$", "")
        return rc.sys.is_windows and entry:gsub("\\", "/"):lower() or entry
      end
      local target = normalize(bin)
      for entry in vim.gsplit(path, sep, { plain = true }) do
        if normalize(entry) == target then
          return
        end
      end
      vim.env.PATH = bin .. sep .. path
    end,
    config = function()
      require("mason").setup({ PATH = vim.env.MASON and "skip" or "prepend" })
    end,
    cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUninstallAll", "MasonUpdate", "MasonLog" },
  },
  {
    "folke/lazydev.nvim",
    ft = "lua", -- only load on lua files
    opts = {
      library = {
        { path = "wezterm-types", mods = { "wezterm" } },
        "plenary.nvim",
        { path = vim.fn.stdpath("config") .. "/lua/rc", words = { "rc" } },
      },
    },
  },
  { "DrKJeff16/wezterm-types", lazy = true },
  {
    "folke/neoconf.nvim",
    config = function()
      require("neoconf").setup({
        import = {
          vscode = false,
          coc = false,
          nlsp = false,
        },
      })
    end,
  },
  {
    "ray-x/go.nvim",
    cond = not vim.g.vscode,
    config = function()
      if vim.fn.executable("gopls") == 1 then
        require("go").setup({
          lsp_cfg = server_opts("gopls"),
          lsp_keymaps = false,
          diagnostic_hdlr = false,
        })
      else
        vim.lsp.config("gopls", server_opts("gopls"))
        vim.lsp.enable("gopls")
      end
    end,
    build = function()
      -- require("go.install").update_all_sync()
    end,
    ft = { "go", "gomod" },
    dependencies = {
      "ray-x/guihua.lua",
      "neovim/nvim-lspconfig",
      "nvim-treesitter/nvim-treesitter",
    },
  },
  {
    -- F# support
    "ionide/Ionide-vim",
    ft = { "fsharp", "fsharp_project" },
    config = function() end,
  },
  {
    "smjonas/inc-rename.nvim",
    config = function()
      require("inc_rename").setup()
    end,
  },
  {
    "neovim/nvim-lspconfig",
    cmd = { "InlayHintsToggle" },
    init = function()
      vim.api.nvim_create_autocmd("User", {
        pattern = "VeryLazy",
        once = true,
        callback = function()
          require("plugins.lsp.keymap").global_map()
          require("plugins.lsp.diagnostic").setup()
          vim.api.nvim_create_autocmd("FileType", {
            group = vim.api.nvim_create_augroup("rc.lsp.enable", {}),
            callback = function(ev)
              enable_for(ev.match)
            end,
          })
          -- Buffers whose FileType fired before lazy.nvim was set up.
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if vim.api.nvim_buf_is_loaded(buf) then
              enable_for(vim.bo[buf].filetype)
            end
          end
        end,
      })
    end,
    config = function()
      require("lspconfig")
      require("plugins.lsp.handlers").setup()

      capabilities = require("plugins.completion").get_lsp_capabilities()
      capabilities.textDocument.completion.completionItem.snippetSupport = true
      capabilities.textDocument.foldingRange = {
        dynamicRegistration = false,
        lineFoldingOnly = true,
      }

      -- autocmd for lsp attach
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("UserLspConfig", {}),
        callback = function(ev)
          local bufnr = ev.buf
          local client = vim.lsp.get_client_by_id(ev.data.client_id)
          assert(client, "client not found")
          -- vim.notify(string.format("  %s", client.name))

          -- attach nvim-navic
          if client.server_capabilities.documentSymbolProvider then
            require("nvim-navic").attach(client, bufnr)
          end

          -- attach codelens
          if client.server_capabilities.codeLensProvider then
            vim.lsp.codelens.enable(true, { bufnr = bufnr })
          end

          require("plugins.lsp.keymap").on_attach(client, bufnr)
        end,
      })

      -- enable inlay hints
      vim.lsp.inlay_hint.enable()
      vim.api.nvim_create_user_command(
        "InlayHintsToggle",
        [[lua vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())]],
        {}
      )
    end,
    dependencies = { "neoconf.nvim" },
    cond = not vim.g.vscode,
  },
}
