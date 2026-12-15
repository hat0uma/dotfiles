return {
  {
    "vim-jp/vimdoc-ja",
    event = { "CmdlineEnter" },
  },
  {
    "dstein64/vim-startuptime",
    cmd = "StartupTime",
  },
  {
    "shellRaining/hlchunk.nvim",
    event = { "BufReadPre", "BufNewFile" },
    config = function()
      require("hlchunk").setup({
        chunk = {
          enable = true,
        },
      })
    end,
  },
  {
    "hat0uma/ghidra.nvim",
    config = function()
      require("ghidra").setup()
    end,
    cmd = { "Ghidra" },
  },
  -- {
  --   "hat0uma/radare2.nvim",
  --   config = function()
  --     require("radare2").setup({})
  --     vim.api.nvim_create_autocmd("FileType", {
  --       pattern = "r2asm",
  --       callback = function()
  --         local actions = require("radare2.ui.disasm_actions")
  --
  --         vim.keymap.set("n", "<CR>", actions.follow, { buffer = true, desc = "Follow call/jump" })
  --         vim.keymap.set("n", "<C-o>", actions.back, { buffer = true, desc = "Go back" })
  --         vim.keymap.set("n", "<C-i>", actions.forward, { buffer = true, desc = "Go forward" })
  --         vim.keymap.set("n", "gx", actions.xrefs_to, { buffer = true, desc = "Xrefs to" })
  --         vim.keymap.set("n", "gX", actions.xrefs_from, { buffer = true, desc = "Xrefs from" })
  --         vim.keymap.set("n", "gd", actions.decompile, { buffer = true, desc = "Decompile" })
  --         vim.keymap.set("n", "gr", actions.rename, { buffer = true, desc = "Rename" })
  --         vim.keymap.set("n", "K", actions.show_op_info, { buffer = true, desc = "Op info" })
  --         vim.keymap.set("n", "gb", actions.toggle_bytes, { buffer = true, desc = "Toggle bytes" })
  --         vim.keymap.set("n", "gc", actions.toggle_cursor_highlight, { buffer = true, desc = "Cursor highlight" })
  --       end,
  --     })
  --   end,
  --   lazy = false,
  -- },
  {
    "hat0uma/deansi.nvim",
    opts = {},
    cmd = { "DeansiEnable", "DeansiDisable", "DeansiToggle" },
  },
  {
    "nvim-lua/plenary.nvim",
    cmd = { "PlenaryBustedDirectory", "PlenaryBustedFile" },
  },
  {
    "Wansmer/treesj",
    config = function()
      require("treesj").setup({
        use_default_keymaps = false,
        max_join_length = 999,
      })
    end,
    keys = {
      { "<leader>j", "<cmd>TSJToggle<cr>" },
    },
  },
  {
    "ThePrimeagen/refactoring.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-treesitter/nvim-treesitter",
    },
    config = function()
      require("refactoring").setup({})
    end,
  },
  {
    "haya14busa/vim-asterisk",
    config = function()
      vim.keymap.set("", "*", "<Plug>(asterisk-z*)", {})
      vim.keymap.set("", "#", "<Plug>(asterisk-z#)", {})
      vim.keymap.set("", "g*", "<Plug>(asterisk-gz*)", {})
      vim.keymap.set("", "g#", "<Plug>(asterisk-gz#)", {})
    end,
    keys = {
      { "*", mode = "" },
      { "#", mode = "" },
      { "g*", mode = "" },
      { "g#", mode = "" },
    },
  },
  {
    "lambdalisue/suda.vim",
    cmd = { "SudaRead", "SudaWrite" },
  },

  {
    "kyazdani42/nvim-web-devicons",
    config = function()
      require("nvim-web-devicons").setup({ default = true })
    end,
  },
  {
    "hat0uma/project.nvim",
    config = function()
      require("project_nvim").setup({
        patterns = {
          ".git",
          ".svn",
        },
        detection_methods = { "pattern", "lsp" },
        ignore_lsp = { "null-ls" },
      })
      require("project_nvim.project").on_buf_enter()
    end,
    event = "VeryLazy",
  },
  {
    "danymat/neogen",
    keys = {
      {
        "<Leader>d",
        function()
          require("neogen").generate({})
        end,
        "n",
      },
    },
    config = function()
      require("neogen").setup({
        enabled = true,
        languages = {
          cs = { template = { annotation_convention = "xmldoc" } },
          typescript = { template = { annotation_convention = "tsdoc" } },
          typescriptreact = { template = { annotation_convention = "tsdoc" } },
        },
      })
    end,
    dependencies = { "nvim-treesitter/nvim-treesitter" },
  },
  {
    "kevinhwang91/nvim-bqf",
    ft = "qf",
    config = function()
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "qf",
        callback = function()
          vim.keymap.set("n", "q", "<Cmd>quit<CR>", { buffer = true })
        end,
      })
    end,
  },
  {
    "numToStr/Comment.nvim",
    config = function()
      require("Comment").setup({
        pre_hook = require("ts_context_commentstring.integrations.comment_nvim").create_pre_hook(),
      })
    end,
    keys = {
      { "gcc", mode = "n" },
      { "gco", mode = "n" },
      { "gcO", mode = "n" },
      { "gcA", mode = "n" },
      { "gc", mode = "v" },
    },
  },
  {
    "andymass/vim-matchup",
    event = "VeryLazy",
    init = function()
      -- Matchup clears this group even when the built-in matchparen is disabled.
      vim.api.nvim_create_augroup("matchparen", { clear = false })
      vim.g.matchup_matchparen_offscreen = { method = "status_manual" }
      vim.g.matchup_matchparen_deferred = 1
      vim.g.matchup_matchparen_deferred_show_delay = 50
      vim.g.matchup_matchparen_deferred_hide_delay = 300
      vim.g.matchup_matchparen_timeout = 100
      vim.g.matchup_matchparen_insert_timeout = 30
      vim.g.matchup_matchpref = {
        html = { tagnameonly = 1 },
        typescriptreact = { tagnameonly = 1 },
      }
    end,
    dependencies = { "nvim-treesitter" },
    cond = not vim.g.vscode,
    config = function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype ~= "" then
          vim.api.nvim_exec_autocmds("FileType", { group = "matchup_filetype", buffer = buf, modeline = false })
        end
      end
    end,
  },
  {
    "uga-rosa/translate.nvim",
    init = function()
      local opts = { silent = true, noremap = true }
      vim.keymap.set("v", "<leader>tj", "<Cmd>Translate JA<CR><Esc>", opts)
      vim.keymap.set("n", "<leader>tj", "viw:Translate JA<CR><Esc>", opts)
      -- translate to English and replace
      vim.keymap.set("v", "<leader>te", "<Cmd>Translate EN -output=replace<CR>", opts)
      vim.keymap.set("n", "<leader>te", "viw:Translate EN -output=replace<CR>", opts)
    end,
    config = function()
      require("translate").setup({
        default = {
          command = "google",
          output = "floating",
        },
      })
    end,
    cmd = { "Translate" },
  },
  {
    "tyru/open-browser.vim",
    config = function()
      vim.keymap.set({ "n", "v" }, "gx", "<Plug>(openbrowser-smart-search)", {})
    end,
    keys = {
      { "gx", mode = { "n", "v" } },
    },
  },
  { "gpanders/nvim-parinfer", ft = { "lisp", "yuck" } },
  -- { "/elkowar/yuck.vim", ft = { "yuck" } },
  { "PProvost/vim-ps1", ft = { "ps1" } },
  { "hashivim/vim-vagrant", ft = { "ruby" } },
  { "cespare/vim-toml", ft = { "toml" } },
  { "kevinoid/vim-jsonc", ft = { "json", "jsonc" } },
  { "aklt/plantuml-syntax", ft = { "plantuml" } },
  {
    "weirongxu/plantuml-previewer.vim",
    ft = { "plantuml" },
    dependencies = {
      "open-browser.vim",
      "plantuml-syntax",
    },
  },

  {
    "pwntester/octo.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-telescope/telescope.nvim",
      "kyazdani42/nvim-web-devicons",
    },
    config = function()
      require("octo").setup()
    end,
    cmd = { "Octo" },
  },
  {
    "mg979/vim-visual-multi",
    config = function()
      -- \\z normal
    end,
    keys = { "<C-n>", "<C-Down>", "<C-Up>" },
  },
  {
    "NvChad/nvim-colorizer.lua",
    cmd = { "ColorizerAttachToBuffer", "ColorizerDetachFromBuffer", "ColorizerReloadAllBuffers", "ColorizerToggle" },
    ft = { "css", "scss", "typescript", "typescriptreact", "javascript", "javascriptreact" },
    config = function(plugin)
      require("colorizer").setup({ filetypes = plugin.ft })
    end,
  },
  {
    "folke/zen-mode.nvim",
    cmd = { "ZenMode" },
  },
  {
    "nmac427/guess-indent.nvim",
    config = function()
      local indent = require("guess-indent")
      indent.setup({})
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" then
          indent.set_from_buffer(buf, true, true)
        end
      end
    end,
    event = "VeryLazy",
    cond = not vim.g.vscode,
  },
  {
    "folke/todo-comments.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "trouble.nvim",
    },
    config = function()
      require("todo-comments").setup({})
    end,
  },
  {
    "luukvbaal/statuscol.nvim",
    config = function()
      local builtin = require("statuscol.builtin")
      require("statuscol").setup({
        relculright = true,
        segments = {
          { sign = { namespace = { "diagnostic" }, maxwidth = 1, colwidth = 2 } },
          { text = { builtin.lnumfunc }, click = "v:lua.ScLa" },
          { text = { " " } },
          {
            sign = {
              namespace = { "gitsign" },
              maxwidth = 1,
              colwidth = 2,
            },
          },
          {
            text = {
              function(args)
                return builtin.foldfunc(args) .. " "
              end,
            },
            click = "v:lua.ScFa",
          },
        },
      })
    end,
    event = "VeryLazy",
  },
  { "stevearc/profile.nvim" },
  {
    "hat0uma/csvview.nvim",
    ---@module "csvview"
    ---@type CsvView.Options
    opts = {
      parser = { comments = { "#", "//" } },
      keymaps = {
        -- Text objects for selecting fields
        textobject_field_inner = { "if", mode = { "o", "x" } },
        textobject_field_outer = { "af", mode = { "o", "x" } },

        -- Excel-like navigation:
        -- Use <Tab> and <S-Tab> to move horizontally between fields.
        -- Use <Enter> and <S-Enter> to move vertically between rows.
        -- Note: In terminals, you may need to enable CSI-u mode to use <S-Tab> and <S-Enter>.
        jump_next_field_end = { "<Tab>", mode = { "n", "v" } },
        jump_prev_field_end = { "<S-Tab>", mode = { "n", "v" } },
        jump_next_row = { "<Enter>", mode = { "n", "v" } },
        jump_prev_row = { "<S-Enter>", mode = { "n", "v" } },
      },
    },
    cmd = {
      "CsvViewEnable",
      "CsvViewDisable",
      "CsvViewToggle",
    },
  },
  {
    "chipsenkbeil/distant.nvim",
    branch = "v0.3",
    config = function()
      require("distant"):setup({})
    end,
    cmd = {
      "DistantInstall",
      "DistantClientVersion",
      "DistantConnect",
      "DistantLaunch",
    },
  },
  {
    "lbrayner/vim-rzip",
    ft = { "zip" },
  },
  {
    "hat0uma/prelive.nvim",
    config = function()
      require("prelive").setup({ server = { port = 0 } })
    end,
    cmd = {
      "PreLiveGo",
      "PreLiveStatus",
      "PreLiveClose",
      "PreLiveCloseAll",
      "PreLiveLog",
    },
  },
  {
    "hat0uma/doxygen-previewer.nvim",
    config = function()
      require("doxygen-previewer").setup({})
    end,
    dependencies = { "hat0uma/prelive.nvim" },
    cmd = {
      "DoxygenOpen",
      "DoxygenUpdate",
      "DoxygenStop",
      "DoxygenLog",
      "DoxygenTempDoxyfileOpen",
    },
  },
  {
    "mattn/vim-maketable",
    cmd = {
      "MakeTable",
      "UnmakeTable",
    },
  },
  {
    "RaafatTurki/hex.nvim",
    config = function()
      require("hex").setup()
    end,
    cmd = {
      "HexDump",
      "HexAssemble",
      "HexToggle",
    },
  },
  {
    "MagicDuck/grug-far.nvim",
    config = function()
      require("grug-far").setup({
        engines = {
          ripgrep = { extraArgs = "--hidden" },
        },
      })
    end,
    cmd = { "GrugFar" },
  },
  {
    "hat0uma/UnityEditor.nvim",
    config = function()
      require("unity-editor").setup({ autorefresh = true })
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "cs",
        callback = function()
          vim.keymap.set("n", "<leader>up", "<Cmd>Unity playmode toggle<CR>", { buffer = true })
          vim.keymap.set("n", "<leader>ur", "<Cmd>Unity refresh<CR>", { buffer = true })
          vim.keymap.set("n", "<leader>ul", "<Cmd>lua Snacks.picker.unity_logs({})<CR>", { buffer = true })
        end,
      })
    end,
    ft = { "cs" },
  },
}
