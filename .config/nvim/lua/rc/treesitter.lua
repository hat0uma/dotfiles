local M = {}

-- Mirror filetype->parser aliases for installed parsers before nvim-treesitter loads on VeryLazy.
local ft_aliases = {
  cs = "c_sharp",
  csharp = "c_sharp",
  gitdiff = "diff",
  gyp = "python",
  javascriptreact = "javascript",
  js = "javascript",
  jsonc = "json",
  jsx = "javascript",
  pandoc = "markdown",
  ps1 = "powershell",
  py = "python",
  sh = "bash",
  ts = "typescript",
  ["typescript.tsx"] = "tsx",
  typescriptreact = "tsx",
}

function M.language(ft)
  return ft_aliases[ft] or vim.treesitter.language.get_lang(ft)
end

function M.setup()
  local ignored_parsers

  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("rc.treesitter", { clear = true }),
    callback = function(ev)
      local ft = ev.match
      if not ft or ft == "" then
        return
      end

      ignored_parsers = ignored_parsers or require("plugins.treesitter.parser").ignored_parsers

      local lang = M.language(ft)
      if not lang or vim.list_contains(ignored_parsers, lang) then
        if vim.b[ev.buf].ts_highlight then
          vim.treesitter.stop(ev.buf)
        end
        return
      end

      local ok, added = pcall(vim.treesitter.language.add, lang)
      if not (ok and added) then
        if vim.b[ev.buf].ts_highlight then
          vim.treesitter.stop(ev.buf)
        end
        rc.fold.apply_provider(ev.buf, nil)
        return
      end

      if vim.b[ev.buf].ts_highlight then
        local active = vim.treesitter.highlighter.active[ev.buf]
        if active and active.tree:lang() == lang then
          rc.fold.apply_provider(ev.buf, lang)
          return
        end
      end

      -- Sets b:ts_highlight = true before runtime syntax/syntax.vim's syntaxset
      -- FileType autocmd runs, bypassing redundant legacy syntax/<ft>.vim.
      local started = pcall(vim.treesitter.start, ev.buf, lang)
      rc.fold.apply_provider(ev.buf, started and lang or nil)
    end,
  })
end

return M
