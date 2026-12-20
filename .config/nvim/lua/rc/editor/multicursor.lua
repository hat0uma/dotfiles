local M = {}
local api = vim.api
local ns = api.nvim_create_namespace("nvim.multicursor")

-- Move only the primary cursor, leaving a secondary cursor at its old position.
local function extend(motion)
  local row, col = unpack(api.nvim_win_get_cursor(0))
  vim.bo.follow = false
  vim.cmd.normal({ motion, bang = true })
  local target = api.nvim_win_get_cursor(0)
  if target[1] ~= row or target[2] ~= col then
    api.nvim_buf_set_extmark(0, ns, row - 1, col, {})
  end
  vim.bo.follow = true
end

function M.next_word()
  vim.cmd.normal({ vim.keycode("<Esc>"), bang = true })
  api.nvim_win_set_cursor(0, api.nvim_buf_get_mark(0, "<"))
  extend("*")
  -- Let Neovim replay the selection at each cursor after the mapping returns.
  api.nvim_feedkeys("viw", "ni", false)
end

local function move_vertical(delta)
  local next_row = api.nvim_win_get_cursor(0)[1] - 1 + delta
  if next_row < 0 or next_row >= api.nvim_buf_line_count(0) then
    return
  end

  -- Search from the adjacent line towards the corresponding buffer boundary.
  local up = delta < 0
  local start = { next_row, up and -1 or 0 }
  local nearest = api.nvim_buf_get_extmarks(0, ns, start, up and 0 or -1, { limit = 1 })[1]
  if nearest then
    local id, target_row, target_col = unpack(nearest)
    -- Keep the remaining cursors in place while promoting the nearest one.
    local follow = vim.bo.follow
    vim.bo.follow = false
    api.nvim_buf_del_extmark(0, ns, id)
    api.nvim_win_set_cursor(0, { target_row + 1, target_col })
    vim.bo.follow = follow
  else
    extend(up and "k" or "j")
  end
end

function M.down()
  move_vertical(1)
end

function M.up()
  move_vertical(-1)
end

function M.clear()
  api.nvim_buf_clear_namespace(0, ns, 0, -1)
end

return M
