local t = function(str)
  return vim.api.nvim_replace_termcodes(str, true, true, true)
end

local WINHIGHLIGHT = "Normal:Normal,FloatBorder:Grey,CursorLine:PmenuSel,Search:None"
local DISABLED_FILETYPES = { "denite-filter", "TelescopePrompt", "LspRenamePrompt" }
local MAX_BUFFER_BYTES = 5 * 1024 * 1024

local function before_cursor_matches(pattern)
  local col = vim.fn.col(".")
  return col >= 3 and vim.api.nvim_get_current_line():sub(col - 2, col - 1):match(pattern) ~= nil
end

local spec = {
  "saghen/blink.cmp",
  version = "1.*",
  cond = not vim.g.vscode,
  event = { "InsertEnter", "CmdlineEnter" },
  dependencies = { "L3MON4D3/LuaSnip" },
  config = function()
    require("blink.cmp").setup({
      enabled = function()
        return not vim.tbl_contains(DISABLED_FILETYPES, vim.bo.filetype)
      end,

      keymap = {
        preset = "none",
        ["<C-space>"] = { "show", "fallback" },
        ["<CR>"] = { "select_and_accept", "fallback" },
        ["<C-e>"] = { "cancel", "fallback" },
        ["<C-p>"] = { "select_prev", "fallback" },
        ["<C-n>"] = { "select_next", "fallback" },
        ["<Tab>"] = {
          "select_next",
          "snippet_forward",
          function()
            local ok, neogen = pcall(require, "neogen")
            if ok and neogen.jumpable() then
              vim.fn.feedkeys(t("<cmd>lua require('neogen').jump_next()<CR>"), "")
              return true
            end
          end,
          "fallback",
        },
        ["<S-Tab>"] = {
          "select_prev",
          "snippet_backward",
          function()
            local ok, neogen = pcall(require, "neogen")
            if ok and neogen.jumpable(-1) then
              vim.fn.feedkeys(t("<cmd>lua require('neogen').jump_prev()<CR>"), "")
              return true
            end
          end,
          "fallback",
        },
      },

      completion = {
        trigger = {
          show_on_blocked_trigger_characters = function()
            if before_cursor_matches("%S ") then
              return { "\n", "\t" }
            end
            return { " ", "\n", "\t" }
          end,
          show_on_x_blocked_trigger_characters = { " ", "'", '"', "(", "{", "[" },
        },
        list = { selection = { preselect = false, auto_insert = true } },
        menu = {
          border = "rounded",
          winhighlight = WINHIGHLIGHT,
          draw = {
            columns = { { "kind_icon" }, { "label", "label_description", gap = 1 }, { "kind" } },
          },
        },
        documentation = {
          auto_show = true,
          window = { border = "rounded", winhighlight = WINHIGHLIGHT },
        },
        accept = { auto_brackets = { enabled = false } },
      },

      cmdline = {
        keymap = { preset = "cmdline" },
        sources = function()
          local type = vim.fn.getcmdtype()
          if type == "/" or type == "?" then
            return { "buffer" }
          end
          if type == ":" or type == "@" then
            return { "path", "cmdline" }
          end
          return {}
        end,
        completion = {
          list = { selection = { preselect = false, auto_insert = true } },
          menu = { auto_show = true },
          ghost_text = { enabled = false },
        },
      },

      snippets = { preset = "luasnip" },
      appearance = { nerd_font_variant = "mono" },

      sources = {
        default = { "lsp", "snippets", "buffer", "path" },
        providers = {
          snippets = {
            override = {
              -- Keep fallback candidates after punctuation even when the LSP returns nothing.
              get_trigger_characters = function()
                return before_cursor_matches("%p ") and { " " } or {}
              end,
            },
          },
          lsp = {
            override = {
              get_completions = function(source, ctx, callback)
                -- Some servers advertise space but return no items for TriggerCharacter.
                if ctx.trigger.character == " " then
                  ctx = setmetatable({ trigger = { kind = "manual" } }, { __index = ctx })
                end
                return source:get_completions(ctx, callback)
              end,
            },
          },
          buffer = {
            opts = {
              get_bufnrs = function()
                local buf = vim.api.nvim_get_current_buf()
                local byte_size = vim.api.nvim_buf_get_offset(buf, vim.api.nvim_buf_line_count(buf))
                if byte_size > MAX_BUFFER_BYTES then
                  return {}
                end
                return { buf }
              end,
            },
          },
          cmdline = {
            -- hide ":resize" for prioritizing ":restart"
            transform_items = function(_, items)
              return vim.tbl_filter(function(item)
                return item.label ~= "resize"
              end, items)
            end,
          },
        },
      },
    })
  end,
}

-- Static mirror of blink.cmp's get_lsp_capabilities() so LSP startup does not
-- have to load blink.cmp before InsertEnter.
local function default_lsp_capabilities()
  return {
    textDocument = {
      completion = {
        completionItem = {
          snippetSupport = true,
          commitCharactersSupport = false,
          documentationFormat = { "markdown", "plaintext" },
          deprecatedSupport = true,
          preselectSupport = false,
          tagSupport = { valueSet = { 1 } },
          insertReplaceSupport = true,
          resolveSupport = {
            properties = {
              "documentation",
              "detail",
              "additionalTextEdits",
              "command",
              "data",
            },
          },
          insertTextModeSupport = { valueSet = { 1 } },
          labelDetailsSupport = true,
        },
        completionList = {
          itemDefaults = {
            "commitCharacters",
            "editRange",
            "insertTextFormat",
            "insertTextMode",
            "data",
          },
        },
        contextSupport = true,
        insertTextMode = 1,
      },
    },
  }
end

return {
  spec = spec,
  get_lsp_capabilities = default_lsp_capabilities,
}
