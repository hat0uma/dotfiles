local M = {}

local replace_register = '"'

local DEFAULT_BLOCKS = {
  { "(", ")" },
  { "[", "]" },
  { "{", "}" },
  { "<", ">" },
  { '"', '"', true },
  { "'", "'", true },
  { "`", "`", true },
}

local function last_char_byte_col(line)
  if #line == 0 then
    return 0
  end
  return vim.fn.byteidx(line, vim.fn.strchars(line) - 1) + 1
end

local function deletion_moves_cursor(wise, end_line, end_col)
  if wise == "char" then
    local line = vim.fn.getline(end_line)
    local last_col = last_char_byte_col(line)
    local buf_end_line = vim.fn.line("$")
    local buf_end_len = #vim.fn.getline("$")
    return (last_col > 0 and end_col >= last_col) or (buf_end_line == end_line and buf_end_len <= end_col)
  elseif wise == "line" then
    return vim.fn.line("$") == end_line
  end
  return false
end

local VISUAL_CMD = {
  char = "v",
  line = "V",
  block = "\22",
}

function M._replace(motion_wise)
  local visual_cmd = VISUAL_CMD[motion_wise]
  if not visual_cmd then
    return
  end

  local reg = (replace_register ~= "" and replace_register) or '"'
  local start_pos = vim.fn.getpos("'[")
  local end_pos = vim.fn.getpos("']")
  local put_cmd = deletion_moves_cursor(motion_wise, end_pos[2], end_pos[3]) and "p" or "P"
  local is_empty = start_pos[2] == end_pos[2] and end_pos[3] < start_pos[3]

  if not is_empty then
    local orig_selection = vim.go.selection
    vim.go.selection = "inclusive"
    local ok, err = pcall(vim.cmd, "normal! `[" .. visual_cmd .. '`]"_d')
    vim.go.selection = orig_selection
    if not ok then
      error(err)
    end
  end

  vim.cmd('normal! "' .. reg .. put_cmd)
end

local function pos_lt(a, b)
  return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2])
end

local function pos_le(a, b)
  return a[1] < b[1] or (a[1] == b[1] and a[2] <= b[2])
end

local function pos_eq(a, b)
  return a[1] == b[1] and a[2] == b[2]
end

local function is_strictly_inside(outer, inner)
  return pos_lt(outer[1], inner[1])
    and pos_lt(inner[1], outer[2])
    and pos_lt(outer[1], inner[2])
    and pos_lt(inner[2], outer[2])
end

local function pos_next(pos)
  local lnum, col = pos[1], pos[2]
  local line = vim.fn.getline(lnum)
  local first_char = vim.fn.strcharpart(line:sub(col), 0, 1)
  local char_len = #first_char > 0 and #first_char or 1
  if col + char_len <= #line then
    return { lnum, col + char_len }
  end
  return { lnum + 1, 1 }
end

local function pos_prev(pos)
  local lnum, col = pos[1], pos[2]
  if col > 1 then
    local prefix = vim.fn.getline(lnum):sub(1, col - 1)
    local prev_char_idx = vim.fn.strchars(prefix) - 1
    return { lnum, vim.fn.byteidx(prefix, prev_char_idx) + 1 }
  end
  if lnum <= 1 then
    return { 1, 1 }
  end
  local prev_line = vim.fn.getline(lnum - 1)
  if #prev_line == 0 then
    return { lnum - 1, 1 }
  end
  return { lnum - 1, last_char_byte_col(prev_line) }
end

local function escape_brackets(s)
  return (s:gsub("[%[%]]", "\\%0"))
end

local function get_blocks()
  local custom = vim.b.textobj_multiblock_blocks
  if type(custom) ~= "table" then
    return DEFAULT_BLOCKS
  end
  local blocks = {}
  for _, b in ipairs(custom) do
    table.insert(blocks, b)
  end
  for _, b in ipairs(DEFAULT_BLOCKS) do
    table.insert(blocks, b)
  end
  return blocks
end

local function compute_sel_range(region, is_inner)
  if is_inner then
    local sel_s = pos_next(region[1])
    local sel_e = pos_prev(region[2])
    if pos_lt(sel_e, sel_s) then
      return nil
    end
    return sel_s, sel_e
  end
  return region[1], region[2]
end

local function collect_regions(blocks, is_inner)
  local seen = {}
  local regions = {}
  local function add_candidate(s, e, equal_line)
    if s[1] == 0 or e[1] == 0 then
      return
    end
    if equal_line and s[1] ~= e[1] then
      return
    end
    local sel_s, sel_e = compute_sel_range({ s, e }, is_inner)
    if not sel_s then
      return
    end
    local key = s[1] .. ":" .. s[2] .. "-" .. e[1] .. ":" .. e[2]
    if not seen[key] then
      seen[key] = true
      table.insert(regions, { s, e, sel_s = sel_s, sel_e = sel_e })
    end
  end

  local cur = vim.api.nvim_win_get_cursor(0)
  local cur_l, cur_c = cur[1], cur[2] + 1
  local cur_line = vim.fn.getline(cur_l)
  local ok_limit, limit = pcall(tonumber, vim.g.textobj_multiblock_search_limit)
  local search_limit = (ok_limit and limit and limit > 0) and limit or 0
  local back_stop = search_limit > 0 and math.max(cur_l - search_limit, 1) or 0
  local fwd_stop = search_limit > 0 and math.min(cur_l + search_limit, vim.fn.line("$")) or 0

  for _, block in ipairs(blocks) do
    local open = block.begin or block[1]
    local close = block["end"] or block[2]
    local eq = block.equal_line == true or block.equal_line == 1 or block[3] == true or block[3] == 1
    if open and close then
      if open == close then
        local pat = escape_brackets(open)
        local s = vim.fn.searchpos(pat, is_inner and "nbWe" or "nbW", back_stop)
        local e = vim.fn.searchpos(pat, is_inner and "nW" or "nWe", fwd_stop)
        add_candidate(s, e, eq)
      else
        local p_open = escape_brackets(open)
        local p_close = escape_brackets(close)
        if cur_line:sub(cur_c, cur_c + #open - 1) == open then
          local e = vim.fn.searchpairpos(p_open, "", p_close, "nW", "", fwd_stop)
          add_candidate({ cur_l, cur_c }, e, eq)
        end
        if cur_line:sub(cur_c, cur_c + #close - 1) == close then
          local s = vim.fn.searchpairpos(p_open, "", p_close, "nbW", "", back_stop)
          add_candidate(s, { cur_l, cur_c }, eq)
        end

        vim.api.nvim_win_set_cursor(0, { cur_l, cur_c - 1 })
        for _ = 1, 32 do
          local s = vim.fn.searchpairpos(p_open, "", p_close, "nbW", "", back_stop)
          if s[1] == 0 then
            break
          end
          vim.api.nvim_win_set_cursor(0, { s[1], s[2] - 1 })
          local e = vim.fn.searchpairpos(p_open, "", p_close, "nW", "", fwd_stop)
          if e[1] == 0 then
            break
          end
          add_candidate(s, e, eq)
        end
        vim.api.nvim_win_set_cursor(0, { cur_l, cur_c - 1 })
      end
    end
  end

  return regions
end

local last_visual = nil

local function peel_innermost(pool)
  local innermost = {}
  local remaining = {}
  for i, r in ipairs(pool) do
    local encloses_other = false
    for j, other in ipairs(pool) do
      if i ~= j and is_strictly_inside(r, other) then
        encloses_other = true
        break
      end
    end
    if encloses_other then
      table.insert(remaining, r)
    else
      table.insert(innermost, r)
    end
  end
  return innermost[1], remaining
end

local function select_multiblock(is_inner)
  local count = vim.v.count1
  local mode = vim.api.nvim_get_mode().mode
  local in_visual = mode == "v" or mode == "V" or mode == "\22"

  local cur_a, cur_b
  local continuing_visual = false
  if in_visual then
    local p1 = vim.fn.getpos("v")
    local p2 = vim.fn.getpos(".")
    local a = { p1[2], p1[3] }
    local b = { p2[2], p2[3] }
    if pos_lt(b, a) then
      cur_a, cur_b = b, a
    else
      cur_a, cur_b = a, b
    end
    local buf = vim.api.nvim_get_current_buf()
    local tick = vim.b[buf].changedtick
    if
      last_visual
      and last_visual.buf == buf
      and last_visual.tick == tick
      and last_visual.is_inner == is_inner
      and pos_eq(last_visual.s, cur_a)
      and pos_eq(last_visual.e, cur_b)
    then
      continuing_visual = true
    end
  end

  local pool = collect_regions(get_blocks(), is_inner)
  if continuing_visual and cur_a then
    local enclosing = {}
    for _, r in ipairs(pool) do
      if pos_le(r.sel_s, cur_a) and pos_le(cur_b, r.sel_e) and not (pos_eq(r.sel_s, cur_a) and pos_eq(r.sel_e, cur_b)) then
        table.insert(enclosing, r)
      end
    end
    pool = enclosing
  end

  local chosen
  for _ = 1, count do
    if #pool == 0 then
      break
    end
    local pick, remaining = peel_innermost(pool)
    if not pick then
      break
    end
    chosen = pick
    pool = remaining
  end

  if not chosen then
    if mode:sub(1, 2) == "no" then
      vim.api.nvim_feedkeys("\27", "nx", false)
    end
    return
  end

  if in_visual then
    vim.cmd("normal! \27")
  end

  vim.api.nvim_win_set_cursor(0, { chosen.sel_s[1], chosen.sel_s[2] - 1 })
  vim.cmd("normal! v")
  vim.api.nvim_win_set_cursor(0, { chosen.sel_e[1], chosen.sel_e[2] - 1 })

  local buf = vim.api.nvim_get_current_buf()
  last_visual = {
    buf = buf,
    tick = vim.b[buf].changedtick,
    is_inner = is_inner,
    s = chosen.sel_s,
    e = chosen.sel_e,
  }
end

-- Surround: sa / sd / sr operators, after rhysd/vim-operator-surround --------
-- sa{motion}{block}  add a block around the motion
-- sd{textobj}        delete the block at both ends of the text object
-- sr{textobj}{block} replace that block

-- Input keys -> block. A key not listed surrounds with the input itself.
local SURROUND_BLOCKS = {
  { keys = { "(", ")" }, block = { "(", ")" } },
  { keys = { "[", "]" }, block = { "[", "]" } },
  { keys = { "{", "}" }, block = { "{", "}" } },
  { keys = { "<", ">" }, block = { "<", ">" } },
  { keys = { '"' }, block = { '"', '"' } },
  { keys = { "'" }, block = { "'", "'" } },
  { keys = { "`" }, block = { "`", "`" } },
  { keys = { " (", " )" }, block = { "( ", " )" } },
  { keys = { " {", " }" }, block = { "{ ", " }" } },
}

-- The block given to the last sa / sr, reused by `.`.
local surround = { block = nil, from_keymap = false }

--- Read keys until they name a block (or can no longer prefix one).
---@return string[]? { open, close }
local function read_block()
  local input = ""
  while true do
    local ok, char = pcall(vim.fn.getcharstr)
    if not ok or char == "\27" or char == "\3" then
      return nil
    end
    input = input .. char
    local prefix = false
    for _, b in ipairs(SURROUND_BLOCKS) do
      for _, key in ipairs(b.keys) do
        if key == input then
          return b.block
        end
        prefix = prefix or vim.startswith(key, input)
      end
    end
    if not prefix then
      return { input, input }
    end
  end
end

--- The block for this sa / sr: asked for when typed, reused by `.`.
local function block_for_op()
  if surround.from_keymap then
    surround.from_keymap = false
    surround.block = read_block()
  end
  return surround.block
end

--- Byte position just after the character at `pos` ({lnum, col}).
local function char_end(pos)
  local text = vim.fn.getline(pos[1]):sub(pos[2])
  return pos[2] + math.max(#vim.fn.strcharpart(text, 0, 1), 1) - 1
end

local function blank_at(pos)
  local line = vim.fn.getline(pos[1])
  return pos[2] > #line or line:sub(pos[2], pos[2]):match("%s") ~= nil
end

--- First/last non-blank positions within `s`..`e` (inclusive), or nil.
local function trim_region(s, e)
  local first, last = vim.deepcopy(s), vim.deepcopy(e)
  while pos_le(first, last) and blank_at(first) do
    first = pos_next(first)
  end
  while pos_le(first, last) and blank_at(last) do
    if pos_eq(last, { 1, 1 }) then
      return nil
    end
    last = pos_prev(last)
  end
  if pos_lt(last, first) then
    return nil
  end
  return first, last
end

local function insert_at(lnum, col, text)
  col = math.min(col, #vim.fn.getline(lnum) + 1)
  vim.api.nvim_buf_set_text(0, lnum - 1, col - 1, lnum - 1, col - 1, { text })
end

--- Surround `s`..`e` (inclusive, {lnum, col}); the end first so `s` stays valid.
local function add_block(s, e, block)
  insert_at(e[1], char_end(e) + 1, block[2])
  insert_at(s[1], s[2], block[1])
end

local function operator_marks()
  local s = vim.api.nvim_buf_get_mark(0, "[")
  local e = vim.api.nvim_buf_get_mark(0, "]")
  return { s[1], s[2] + 1 }, { e[1], e[2] + 1 }
end

--- The per-line {start, end} positions of a blockwise operator region.
local function block_segments()
  local segments = {}
  for _, seg in ipairs(vim.fn.getregionpos(vim.fn.getpos("'["), vim.fn.getpos("']"), { type = "\22" })) do
    local first, last = seg[1], seg[2]
    if vim.fn.getline(first[2]):match("%S") and last[3] > 0 then
      table.insert(segments, { { first[2], first[3] }, { last[2], math.min(last[3], #vim.fn.getline(last[2])) } })
    end
  end
  return segments
end

local function append(wise, block)
  if wise == "line" then
    local s, e = operator_marks()
    local last = vim.fn.getline(e[1])
    insert_at(e[1], #last + 1, block[2])
    insert_at(s[1], 1, block[1])
  elseif wise == "block" then
    local segments = block_segments()
    for i = #segments, 1, -1 do
      add_block(segments[i][1], segments[i][2], block)
    end
  else
    local s, e = operator_marks()
    -- Skip the blanks at both ends unless that is all there is.
    local first, last = trim_region(s, e)
    add_block(first or s, last or e, block)
  end
end

--- The block at both ends of `s`..`e` (blanks skipped): a known block, else
--- the longest run of the same characters at both ends ("**bold**").
---@return { open: integer[], close: integer[], block: string[] }?
local function find_block(s, e)
  local first, last = trim_region(s, e)
  if not first then
    return nil
  end
  -- The region's text from its first and up to its last non-blank character.
  local head, tail
  if first[1] == last[1] then
    head = vim.fn.getline(first[1]):sub(first[2], char_end(last))
    tail = head
  else
    head = vim.fn.getline(first[1]):sub(first[2])
    tail = vim.fn.getline(last[1]):sub(1, char_end(last))
  end
  local function found(open, close)
    local close_pos = { last[1], char_end(last) - #close + 1 }
    if first[1] == last[1] and close_pos[2] < first[2] + #open then
      return nil -- the two ends overlap
    end
    return { open = first, close = close_pos, block = { open, close } }
  end
  for _, b in ipairs(SURROUND_BLOCKS) do
    local open, close = b.block[1], b.block[2]
    if vim.startswith(head, open) and vim.endswith(tail, close) then
      local hit = found(open, close)
      if hit then
        return hit
      end
    end
  end
  -- Compare whole characters: a byte-wise run would split multibyte ones.
  local head_chars, tail_chars = vim.fn.strchars(head), vim.fn.strchars(tail)
  local n = 0
  while
    n < head_chars
    and n < tail_chars
    and (first[1] ~= last[1] or 2 * (n + 1) <= head_chars)
    and vim.fn.strcharpart(head, n, 1) == vim.fn.strcharpart(tail, tail_chars - 1 - n, 1)
  do
    n = n + 1
  end
  if n > 0 then
    local run = vim.fn.strcharpart(head, 0, n)
    return found(run, run)
  end
  return nil
end

--- Replace (or delete, with no `block`) the block at both ends of `s`..`e`.
local function replace_block(s, e, block)
  local hit = find_block(s, e)
  if not hit then
    vim.notify("no block matches to the region", vim.log.levels.WARN)
    return
  end
  local c, o = hit.close, hit.open
  vim.api.nvim_buf_set_text(0, c[1] - 1, c[2] - 1, c[1] - 1, c[2] - 1 + #hit.block[2], { block and block[2] or "" })
  vim.api.nvim_buf_set_text(0, o[1] - 1, o[2] - 1, o[1] - 1, o[2] - 1 + #hit.block[1], { block and block[1] or "" })
end

local function replace(wise, block)
  if wise == "block" then
    local segments = block_segments()
    for i = #segments, 1, -1 do
      replace_block(segments[i][1], segments[i][2], block)
    end
  else
    local s, e = operator_marks()
    if wise == "line" then
      s[2], e[2] = 1, math.max(#vim.fn.getline(e[1]), 1)
    end
    replace_block(s, e, block)
  end
end

--- Run `f` and put the cursor back where it was (as vim-operator-surround).
local function keep_cursor(f)
  local cursor = vim.api.nvim_win_get_cursor(0)
  f()
  cursor[1] = math.min(cursor[1], vim.api.nvim_buf_line_count(0))
  cursor[2] = math.min(cursor[2], math.max(#vim.fn.getline(cursor[1]) - 1, 0))
  vim.api.nvim_win_set_cursor(0, cursor)
end

function M._surround_append(wise)
  local block = block_for_op()
  if block then
    keep_cursor(function()
      append(wise, block)
    end)
  end
end

function M._surround_delete(wise)
  keep_cursor(function()
    replace(wise, nil)
  end)
end

function M._surround_replace(wise)
  local block = block_for_op() -- asked first, before any change (undo)
  if block then
    keep_cursor(function()
      replace(wise, block)
    end)
  end
end

function M.setup()
  vim.keymap.set({ "n", "x" }, "_", function()
    replace_register = vim.v.register
    vim.go.operatorfunc = "v:lua.require'rc.operator_textobj'._replace"
    return "g@"
  end, { expr = true, silent = true, desc = "Replace with register" })

  vim.keymap.set({ "o", "x" }, "ib", function()
    select_multiblock(true)
  end, { silent = true, desc = "Inner multiblock" })

  vim.keymap.set({ "o", "x" }, "ab", function()
    select_multiblock(false)
  end, { silent = true, desc = "Around multiblock" })

  local function surround_op(name, motion)
    return function()
      surround.from_keymap = true
      vim.go.operatorfunc = "v:lua.require'rc.operator_textobj'." .. name
      return "g@" .. (motion or "")
    end
  end
  vim.keymap.set({ "n", "x" }, "sa", surround_op("_surround_append"), { expr = true, desc = "Surround: add" })
  vim.keymap.set("n", "sasa", surround_op("_surround_append", "_"), { expr = true, desc = "Surround: add around the line" })
  vim.keymap.set({ "n", "x" }, "sd", surround_op("_surround_delete"), { expr = true, desc = "Surround: delete" })
  vim.keymap.set({ "n", "x" }, "sr", surround_op("_surround_replace"), { expr = true, desc = "Surround: replace" })
  -- With the multiblock text object (remapped `ab`): the nearest block.
  vim.keymap.set("n", "sdd", surround_op("_surround_delete", "ab"), { expr = true, remap = true, desc = "Surround: delete the nearest" })
  vim.keymap.set("n", "srr", surround_op("_surround_replace", "ab"), { expr = true, remap = true, desc = "Surround: replace the nearest" })
end

return M
