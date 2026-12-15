local M = {
  {
    "kylechui/nvim-surround",
    init = function()
      vim.g.nvim_surround_no_normal_mappings = true
      vim.g.nvim_surround_no_visual_mappings = true
      vim.g.nvim_surround_no_insert_mappings = true
    end,
    opts = {
      aliases = {
        ["b"] = { "}", "]", ")", ">", '"', "'", "`" },
      },
    },
    keys = {
      { "sdd", "<Plug>(nvim-surround-delete)b", mode = "n", silent = true },
      { "srr", "<Plug>(nvim-surround-change)b", mode = "n", silent = true },
      {
        "<C-g>s",
        "<Plug>(nvim-surround-insert)",
        mode = "i",
        desc = "Add a surrounding pair around the cursor (insert mode)",
      },
      {
        "<C-g>S",
        "<Plug>(nvim-surround-insert-line)",
        mode = "i",
        desc = "Add a surrounding pair around the cursor, on new lines (insert mode)",
      },
      {
        "sa",
        "<Plug>(nvim-surround-normal)",
        mode = "n",
        desc = "Add a surrounding pair around a motion (normal mode)",
      },
      {
        "sasa",
        "<Plug>(nvim-surround-normal-cur)",
        mode = "n",
        desc = "Add a surrounding pair around the current line (normal mode)",
      },
      {
        "sa",
        "<Plug>(nvim-surround-visual)",
        mode = "x",
        desc = "Add a surrounding pair around a visual selection",
      },
      {
        "sasa",
        "<Plug>(nvim-surround-visual-line)",
        mode = "x",
        desc = "Add a surrounding pair around a visual selection, on new lines",
      },
      {
        "sd",
        "<Plug>(nvim-surround-delete)",
        mode = "n",
        desc = "Delete a surrounding pair",
      },
      {
        "sr",
        "<Plug>(nvim-surround-change)",
        mode = "n",
        desc = "Change a surrounding pair",
      },
    },
  },
}
return M
