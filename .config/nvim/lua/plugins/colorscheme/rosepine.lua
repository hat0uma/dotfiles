local rosepine_opts = {
  variant = "auto", -- auto, main, moon, or dawn
  dark_variant = "moon", -- main, moon, or dawn
  -- dim_inactive_windows = true,
  styles = {
    italic = false,
    bold = true,
    transparency = false,
  },
  palette = {
    dawn = {
      text = "#575279",
    },
  },
  highlight_groups = {
    Comment = { fg = "muted" },
  },
}

return {
  "rose-pine/neovim",
  name = "rose-pine",
  lazy = false,
  config = function()
    if vim.g._rc_colorscheme_cached and not vim.g._rc_colorscheme_force_rebuild then
      return
    end
    local rebuilding = vim.g._rc_colorscheme_force_rebuild == true
    require("rose-pine").setup(rosepine_opts)
    if rebuilding then
      vim.cmd("noautocmd colorscheme rose-pine-dawn")
    else
      vim.cmd.colorscheme("rose-pine-dawn")
    end
    -- Rose Pine reports the family name even when loading a specific variant.
    vim.g.colors_name = "rose-pine-dawn"
    vim.g._rc_colorscheme_force_rebuild = nil
    require("rc.colorscheme_cache").build()
    if rebuilding then
      vim.api.nvim_exec_autocmds("ColorScheme", { pattern = "rose-pine-dawn", modeline = false })
    end
  end,

  --- @return rc.StatuslinePalette
  get_statusline_palette = function()
    if not package.loaded["rose-pine.palette"] then
      require("rose-pine.config").extend_options({ palette = rosepine_opts.palette })
    end
    local rosepine = require("rose-pine.palette")
    --- @type table <string,string>
    local palette = {
      bg = rosepine.base,
      bg2 = rosepine.surface,
      fg = rosepine.text,
      -- other colors
      yellow = rosepine.gold,
      cyan = rosepine.foam,
      darkblue = rosepine.pine,
      green = rosepine.leaf,
      orange = rosepine.rose,
      purple = rosepine.iris,
      magenta = rosepine.rose,
      grey = rosepine.muted,
      blue = rosepine.foam,
      red = rosepine.love,
    }
    palette.separator_highlight = { palette.fg, palette.bg }
    palette.vimode_fg = rosepine.base
    palette.vimode_override = {
      n = { color = rosepine.rose },
      v = { color = rosepine.iris },
      [""] = { color = rosepine.iris },
      V = { color = rosepine.iris },
    }
    return palette
  end,
}
