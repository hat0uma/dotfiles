local words_denylist = {
  ["gina-status"] = true,
  ["gina-commit"] = true,
  TelescopePrompt = true,
  toggleterm = true,
  terminal = true,
  lir = true,
  Trouble = true,
}

return {
  "folke/snacks.nvim",
  priority = 1000,
  lazy = false,
  init = function()
    require("plugins.snacks.picker").init()
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.ui.select = function(...)
      return Snacks.picker.select(...)
    end
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.ui.input = function(...)
      return Snacks.input(...)
    end
  end,
  config = function()
    -- hlchunk.nvim's default chunk colour (rose-pine's SnacksIndentChunk is ~invisible on dawn).
    local function set_indent_hl()
      vim.api.nvim_set_hl(0, "RcIndentChunk", { fg = "#806d9c" })
    end
    set_indent_hl()
    vim.api.nvim_create_autocmd("ColorScheme", { callback = set_indent_hl })

    require("snacks").setup({
      bigfile = {
        enabled = true,
        notify = true,
        size = 1 * 1024 * 1024,
        -- Enable or disable features when big file detected
        ---@param ctx {buf: number, ft:string}
        setup = function(ctx)
          if vim.fn.exists(":NoMatchParen") == 2 then
            vim.cmd.NoMatchParen()
          else
            vim.g.matchup_matchparen_enabled = 0
          end
          Snacks.util.wo(0, { foldmethod = "manual", statuscolumn = "", conceallevel = 0 })
          vim.schedule(function()
            vim.bo[ctx.buf].syntax = ctx.ft
          end)
          vim.b[ctx.buf].snacks_words = false
          vim.b[ctx.buf].snacks_indent = false
        end,
      },
      indent = {
        enabled = true,
        indent = { enabled = false },
        animate = { enabled = false },
        -- Mimic hlchunk: only nested scopes are drawn (as chunks); scope.enabled=false skips the
        -- plain scope line for top-level / non-code scopes (it hid listchars in .txt/.md).
        -- cursor=false: pick the scope from the line's indent, not the cursor column.
        -- treesitter.blocks: climb to the enclosing block/function like hlchunk's ts_node_type
        -- instead of chunking e.g. a method chain.
        scope = {
          enabled = false,
          cursor = false,
          hl = "RcIndentChunk",
          treesitter = {
            blocks = {
              enabled = true,
              -- generic
              "function_declaration",
              "function_definition",
              "method_declaration",
              "method_definition",
              "class_declaration",
              "class_definition",
              "do_statement",
              "while_statement",
              "repeat_statement",
              "if_statement",
              "for_statement",
              -- rust
              "block",
              "function_item",
              "closure_expression",
              "impl_item",
              "struct_item",
              "enum_item",
              "match_expression",
              "match_arm",
              "if_expression",
              "for_expression",
              "while_expression",
              "loop_expression",
              -- lua
              "function_call",
              "table_constructor",
              "return_statement",
              -- c/c++/c#
              "compound_statement",
              "switch_statement",
              "namespace_definition",
            },
          },
        },
        chunk = {
          enabled = true,
          hl = "RcIndentChunk",
          char = {
            corner_top = "╭",
            corner_bottom = "╰",
            horizontal = "─",
            vertical = "│",
            arrow = ">",
          },
        },
      },
      input = { enabled = false },
      notifier = { enabled = true },
      picker = require("plugins.snacks.picker").opts,
      words = {
        enabled = true,
        debounce = 100,
        filter = function(buf)
          return vim.g.snacks_words ~= false
            and vim.b[buf].snacks_words ~= false
            and not words_denylist[vim.bo[buf].filetype]
        end,
      },
    })

    -- Deferred lazy.nvim loads snacks after BufReadPost already fired for initial buffers.
    vim.api.nvim_create_autocmd("User", {
      pattern = "VeryLazy",
      once = true,
      callback = function()
        if not Snacks.indent.enabled then
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= "" then
              Snacks.indent.enable()
              break
            end
          end
        end
      end,
    })
  end,
}
