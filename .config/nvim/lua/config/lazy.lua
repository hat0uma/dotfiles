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
      -- Preserve the SDK added by Vima before lazy resets runtimepath.
      paths = vim.g.vima and vim.tbl_filter(function(path)
        return path:match("runtime%-lua$") ~= nil
      end, vim.opt.rtp:get()) or {},
      disabled_plugins = {
        "dir",
        "gzip",
        "matchit",
        "matchparen",
        "net",
        "netrwPlugin",
        "osc52",
        "rplugin",
        "shada",
        "spellfile",
        "tarPlugin",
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
