local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "--single-branch",
    "https://github.com/folke/lazy.nvim.git",
    lazypath,
  })
end
vim.opt.runtimepath:prepend(lazypath)

require("lazy").setup("plugins", {
  defaults = { lazy = true },
  performance = {
    cache = {
      enabled = true,
    },
    rtp = {
      disabled_plugins = {
        -- "gzip",
        "matchit",
        "matchparen",
        "netrwPlugin",
        "osc52",
        "rplugin",
        -- "tarPlugin",
        "tohtml",
        "tutor",
        -- "zipPlugin",
      },
    },
  },
  -- profiling = {
  --   loader = true,
  --   require = true,
  -- },
})

if vim.v.vim_did_enter == 1 then
  -- Deferred startup path: UIEnter already fired before lazy.nvim initialized.
  pcall(function()
    require("lazy.stats").on_ui_enter()
  end)

  if not vim.g.did_very_lazy then
    vim.g.did_very_lazy = true
    vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy", modeline = false })
  end

  -- Replay lazy.nvim event/ft handlers for buffers already loaded before setup().
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      vim.api.nvim_buf_call(buf, function()
        local name = vim.api.nvim_buf_get_name(buf)
        if name ~= "" and vim.bo[buf].buftype == "" and vim.bo[buf].filetype == "" then
          vim.cmd("filetype detect")
        end
        if name ~= "" then
          vim.api.nvim_exec_autocmds("BufReadPost", {
            group = "lazy_handler_event",
            buffer = buf,
            modeline = false,
          })
        end
        if vim.bo[buf].filetype ~= "" then
          vim.api.nvim_exec_autocmds("FileType", {
            group = "lazy_handler_event",
            buffer = buf,
            modeline = false,
          })
        end
        vim.api.nvim_exec_autocmds("BufEnter", {
          group = "lazy_handler_event",
          buffer = buf,
          modeline = false,
        })
      end)
    end
  end
elseif vim.tbl_contains(vim.v.argv, "--headless") then
  -- lazy.nvim normally schedules VeryLazy from UIEnter, which never fires in
  -- headless sessions. Keep the same deferred setup for scripts and tests.
  vim.schedule(function()
    if not vim.g.did_very_lazy and vim.v.exiting == vim.NIL then
      vim.g.did_very_lazy = true
      vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy", modeline = false })
    end
  end)
end
