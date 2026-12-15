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
end

return M
