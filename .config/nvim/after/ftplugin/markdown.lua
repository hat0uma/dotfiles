local api = vim.api
local buf = api.nvim_get_current_buf()
local ns = api.nvim_create_namespace("daydream_markdown")
local group = api.nvim_create_augroup("DaydreamMarkdown" .. buf, { clear = true })
local query

local function refresh()
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  if vim.g.colors_name ~= "daydream" then
    return
  end
  local parser = vim.treesitter.get_parser(buf, "markdown", { error = false })
  if not parser then
    return
  end
  query = query or vim.treesitter.query.parse("markdown", [[
    (atx_heading (atx_h1_marker)) @H1
    (atx_heading (atx_h2_marker)) @H2
    (atx_heading (atx_h3_marker)) @H3
    (atx_heading (atx_h4_marker)) @H4
    (atx_heading (atx_h5_marker)) @H5
    (atx_heading (atx_h6_marker)) @H6
    (setext_heading (setext_h1_underline)) @H1
    (setext_heading (setext_h2_underline)) @H2
    [(fenced_code_block) (indented_code_block)] @Code
    (block_quote) @Quote
  ]])
  local tree = parser:parse()[1]
  if not tree then
    return
  end
  for id, node in query:iter_captures(tree:root(), buf) do
    local kind = query.captures[id]
    local first, _, last, col = node:range()
    -- Include the newline so hl_eol fills the window, even on empty lines.
    api.nvim_buf_set_extmark(buf, ns, first, 0, {
      end_row = last + (col > 0 and 1 or 0),
      end_col = 0,
      hl_group = "DaydreamMarkdown" .. kind,
      hl_eol = true,
      priority = kind == "Quote" and 80 or 90,
    })
  end
end

api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP", "BufWinEnter" }, {
  group = group,
  buffer = buf,
  callback = refresh,
})
api.nvim_create_autocmd("ColorScheme", {
  group = group,
  callback = function()
    if api.nvim_buf_is_loaded(buf) then
      refresh()
    end
  end,
})
api.nvim_create_autocmd("BufWipeout", {
  group = group,
  buffer = buf,
  callback = function()
    api.nvim_del_augroup_by_id(group)
  end,
})
vim.b.undo_ftplugin = table.concat({
  vim.b.undo_ftplugin or "",
  ("call nvim_del_augroup_by_id(%d)"):format(group),
  ("call nvim_buf_clear_namespace(0, %d, 0, -1)"):format(ns),
}, "\n")
refresh()
