return {
  {
    "rachartier/tiny-cmdline.nvim",
    cond = not vim.g.vscode,
    event = "CmdlineEnter",
    config = function()
      vim.api.nvim_set_hl(0, "TinyCmdlineNormal", { link = "Normal" })
      require("tiny-cmdline").setup({
        width = {
          value = 60,
          min = 40,
          max = 80,
        },
        position = {
          x = "50%",
          y = "15%",
        },
        border = "rounded",
        native_types = {},
        on_reposition = require("tiny-cmdline").adapters.blink,
      })
    end,
  },
}
