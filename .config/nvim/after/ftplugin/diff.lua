local api = vim.api
local ts = vim.treesitter
local buf = api.nvim_get_current_buf()
local ns = api.nvim_create_namespace("rc.diff")
local group = api.nvim_create_augroup("rc.diff." .. buf, { clear = true })

local function colors()
  local function hl(name)
    return api.nvim_get_hl(0, { name = name, link = false })
  end
  local fg = hl("Normal").fg
  api.nvim_set_hl(0, "PatchHunk", { fg = hl("Special").fg, bg = hl("DiffChange").bg, bold = true })
  for _, kind in ipairs({ "Add", "Delete" }) do
    local base = "NeogitDiff" .. kind
    local bg = hl(base).bg or hl("Diff" .. kind).bg
    api.nvim_set_hl(0, "Patch" .. kind, { fg = fg, bg = bg })
    api.nvim_set_hl(0, "Patch" .. kind .. "Cursor", { bg = hl(base .. "Cursor").bg or bg })
    api.nvim_set_hl(0, "Patch" .. kind .. "Word", { bg = hl(base .. "Inline").bg or hl("DiffText").bg, bold = true })
  end
end

local function paint(row, first, last, name, priority)
  return api.nvim_buf_set_extmark(buf, ns, row, first, {
    end_row = last and row or row + 1,
    end_col = last or 0,
    hl_eol = not last,
    hl_group = name,
    priority = priority,
  })
end

-- Keep byte offsets in the original line, including the diff marker.
local function tokens(line)
  local words, offsets = {}, {}
  local pos = 1
  while pos <= #line do
    local start = line:find("%S", pos)
    if not start then
      break
    end
    local word = line:match("^[%w_\128-\255]+", start) or line:sub(start, start)
    words[#words + 1], offsets[#offsets + 1] = word, start
    pos = start + #word
  end
  return words, offsets
end

local function word_diff(old, new)
  if #old.text + #new.text > 2000 then
    return
  end
  local a, ai = tokens(old.text)
  local b, bi = tokens(new.text)
  if #a == 0 or #b == 0 then
    return
  end
  local function mark(row, words, offsets, start, count, name)
    for i = start, start + count - 1 do
      paint(row, offsets[i], offsets[i] + #words[i], name, 150)
    end
  end
  local diff = (vim.text and vim.text.diff) or vim.diff
  local changes = diff(table.concat(a, "\n") .. "\n", table.concat(b, "\n") .. "\n", { result_type = "indices" })
  for _, d in ipairs(changes) do
    mark(old.row, a, ai, d[1], d[2], "PatchDeleteWord")
    mark(new.row, b, bi, d[3], d[4], "PatchAddWord")
  end
end

-- Parse each side separately. Context is shared, so only paint it on the new side.
local function syntax(lines, lang, skip_context)
  if not lang or #lines == 0 or #lines > 1500 then
    return
  end
  local source = {}
  for i, line in ipairs(lines) do
    source[i] = line.text
  end
  source = table.concat(source, "\n")
  if #source > 128 * 1024 then
    return
  end
  local parser = ts.get_string_parser(source, lang)
  local query = ts.query.get(lang, "highlights")
  if not query then
    return
  end
  local tree = parser:parse()[1]
  for id, node, meta in query:iter_captures(tree:root(), source) do
    local name = query.captures[id]
    if not name:match("^_") and name ~= "spell" and name ~= "nospell" then
      local sr, sc, _, er, ec = unpack(ts.get_range(node, source, meta[id]))
      local priority = tonumber(meta.priority or (meta[id] and meta[id].priority)) or 100
      for i = sr, math.min(er, #lines - 1) do
        local line = lines[i + 1]
        local first = i == sr and sc or 0
        local last = i == er and ec or #line.text
        if last > first and not (skip_context and line.context) then
          paint(line.row, first + 1, last + 1, "@" .. name .. "." .. lang, priority + 20)
        end
      end
    end
  end
  return true
end

local function language(header)
  local path = header:sub(5):match("^[^\t]*"):gsub('^"(.*)"$', "%1")
  if path == "/dev/null" then
    return
  end
  local ft = vim.filetype.match({ filename = path })
  local lang = ft and require("rc.treesitter").language(ft)
  if lang and ts.language.add(lang) then
    return lang
  end
end

local last_tick, cursor_mark, cursor_row
local changes = {}

-- Only replace the background, below syntax and word highlights.
local function update_cursor(ev)
  local row = api.nvim_win_get_cursor(0)[1] - 1
  if ev and ev.event == "WinLeave" then
    row = nil
  end
  if row == cursor_row then
    return
  end
  if cursor_mark then
    api.nvim_buf_del_extmark(buf, ns, cursor_mark)
    cursor_mark = nil
  end
  cursor_row = row
  if changes[row] then
    cursor_mark = paint(row, 0, nil, changes[row] .. "Cursor", 111)
  end
end

local function refresh()
  local tick = api.nvim_buf_get_changedtick(buf)
  if tick == last_tick then
    return
  end
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  changes, cursor_mark, cursor_row = {}, nil, nil
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local old_lang, new_lang
  local i = 1
  while i <= #lines do
    local line = lines[i]
    local a, b = line:match("^@@ %-%d+(,?%d*) %+%d+(,?%d*) @@")
    if a then
      paint(i - 1, 0, nil, "PatchHunk", 110)
      local left, right = tonumber(a:sub(2)) or 1, tonumber(b:sub(2)) or 1
      local old, new, removed, added = {}, {}, {}, {}
      local has_deletions = false
      local function flush()
        if #removed == #added then
          for j, entry in ipairs(removed) do
            word_diff(entry, added[j])
          end
        end
        removed, added = {}, {}
      end
      i = i + 1
      while i <= #lines and (left > 0 or right > 0) do
        local sign = lines[i]:sub(1, 1)
        local entry = { row = i - 1, text = lines[i]:sub(2), context = sign == " " }
        if sign == "-" and left > 0 then
          has_deletions = true
          changes[i - 1] = "PatchDelete"
          paint(i - 1, 0, nil, "PatchDelete", 110)
          paint(i - 1, 0, 1, "Removed", 120)
          old[#old + 1], removed[#removed + 1] = entry, entry
          left = left - 1
        elseif sign == "+" and right > 0 then
          changes[i - 1] = "PatchAdd"
          paint(i - 1, 0, nil, "PatchAdd", 110)
          paint(i - 1, 0, 1, "Added", 120)
          new[#new + 1], added[#added + 1] = entry, entry
          right = right - 1
        elseif sign == " " then
          flush()
          old[#old + 1], new[#new + 1] = entry, entry
          left, right = left - 1, right - 1
        elseif sign ~= "\\" then
          break
        end
        i = i + 1
      end
      flush()
      -- Missing queries or partial code must not interrupt the remaining hunks.
      local ok, highlighted = pcall(syntax, new, new_lang, false)
      if has_deletions or not (ok and highlighted) then
        pcall(syntax, old, old_lang, ok and highlighted)
      end
    else
      if line:match("^diff ") then
        old_lang, new_lang = nil, nil
      elseif line:match("^%-%-%- ") and (lines[i + 1] or ""):match("^%+%+%+ ") then
        local old_ok, before = pcall(language, line)
        local new_ok, after = pcall(language, lines[i + 1])
        old_lang, new_lang = old_ok and before or nil, new_ok and after or nil
        i = i + 1
      end
      i = i + 1
    end
  end
  last_tick = tick
  update_cursor()
end

colors()
refresh()
api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "WinEnter", "WinLeave", "BufEnter" }, {
  group = group,
  buffer = buf,
  callback = update_cursor,
})
api.nvim_create_autocmd("ColorScheme", { group = group, callback = colors })
api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP", "BufWinEnter" }, {
  group = group,
  buffer = buf,
  callback = refresh,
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
