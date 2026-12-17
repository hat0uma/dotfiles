return {
  {
    -- Kept disabled as a local reference for server configurations (managed in lsp/*.lua).
    "neovim/nvim-lspconfig",
    enabled = false,
  },
  {
    "p00f/clangd_extensions.nvim",
    ft = { "c", "cpp", "objc", "objcpp", "cuda" },
    cond = not vim.g.vscode,
    opts = {},
  },
  "Hoffs/omnisharp-extended-lsp.nvim",
  "b0o/schemastore.nvim",
  {
    "williamboman/mason.nvim",
    init = function()
      local root = vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
      local bin = vim.fs.joinpath(root, "bin")
      if vim.fn.isdirectory(bin) == 0 then
        return
      end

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
      vim.api.nvim_create_user_command("MasonInstallDefaults", function()
        vim.cmd.MasonInstall({
          "css-lsp",
          "eslint-lsp",
          "json-lsp",
          "lua-language-server",
          "markdownlint-cli2",
          "powershell-editor-services",
          "prettierd",
          "pyright",
          "ruff",
          "mypy",
          "shellcheck",
          "shfmt",
          "stylua",
          "vtsls",
        })
      end, { desc = "Install the usual LSP servers and tools" })
    end,
    cmd = {
      "Mason",
      "MasonInstall",
      "MasonInstallDefaults",
      "MasonUninstall",
      "MasonUninstallAll",
      "MasonUpdate",
      "MasonLog",
    },
  },
  {
    "folke/lazydev.nvim",
    cmd = "LazyDev",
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
}
