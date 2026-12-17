local M = {}

local api = vim.api

local ns = api.nvim_create_namespace("rc.fold")
local has_folds_query = {} ---@type table<string, boolean>

--- Return whether `lang` has a treesitter `folds` query (cached per language).
---@param lang string
---@return boolean
function M.has_ts_folds(lang)
  local cached = has_folds_query[lang]
  if cached == nil then
    local ok, q = pcall(vim.treesitter.query.get, lang, "folds")
    cached = ok and q ~= nil
    has_folds_query[lang] = cached
  end
  return cached
end

--- Configure foldmethod/foldexpr for windows displaying `buf` (`treesitter` -> `indent` fallback).
---@param buf integer
---@param lang? string
function M.apply_provider(buf, lang)
  if vim.bo[buf].buftype ~= "" then
    return
  end
  local use_ts = lang ~= nil and M.has_ts_folds(lang)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if use_ts then
      vim.wo[win].foldmethod = "expr"
      vim.wo[win].foldexpr = "v:lua.vim.treesitter.foldexpr()"
    else
      vim.wo[win].foldmethod = "indent"
      vim.wo[win].foldexpr = "0"
    end
  end
end

--- Collect Treesitter-highlighted chunks for the trimmed contents of `row` (0-indexed).
---@param buf integer
---@param row integer
---@return [string, string][]
local function highlight_end_line(buf, row)
  local raw = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not raw then
    return {}
  end
  local trimmed = raw:match("^%s*(.-)%s*$")
  if not trimmed or trimmed == "" then
    return {}
  end
  local lead_ws = raw:match("^(%s*)") or ""
  local start_col = #lead_ws
  local end_col = start_col + #trimmed

  local hl_active = vim.treesitter.highlighter.active[buf]
  if not hl_active then
    return { { trimmed, "Folded" } }
  end

  -- Map each byte offset in [start_col, end_col) to its highest-priority highlight group.
  local len = end_col - start_col
  local groups = {} ---@type table<integer, string>
  local prios = {} ---@type table<integer, integer>

  hl_active.tree:for_each_tree(function(tstree, tree)
    if not tstree then
      return
    end
    local root = tstree:root()
    local r_start, _, r_end, _ = root:range()
    if row < r_start or row > r_end then
      return
    end
    local lang = tree:lang()
    local ok_q, query = pcall(vim.treesitter.query.get, lang, "highlights")
    if not ok_q or not query then
      return
    end
    for id, node, metadata in query:iter_captures(root, buf, row, row + 1) do
      local cap = query.captures[id]
      if cap and not cap:match("^_") then
        local sr, sc, er, ec = node:range()
        local c0 = (sr == row) and sc or 0
        local c1 = (er == row) and ec or end_col
        c0 = math.max(c0, start_col)
        c1 = math.min(c1, end_col)
        if c0 < c1 then
          local prio = tonumber(metadata and metadata.priority) or 100
          local hl = "@" .. cap .. "." .. lang
          for idx = c0 - start_col + 1, c1 - start_col do
            if prio >= (prios[idx] or 0) then
              prios[idx] = prio
              groups[idx] = hl
            end
          end
        end
      end
    end
  end)

  local chunks = {} ---@type [string, string][]
  local i = 1
  while i <= len do
    local g = groups[i] or "Folded"
    local j = i + 1
    while j <= len and (groups[j] or "Folded") == g do
      j = j + 1
    end
    chunks[#chunks + 1] = { trimmed:sub(i, j - 1), g }
    i = j
  end
  return chunks
end

local end_line_cache = {} ---@type table<integer, { tick: integer, rows: table<integer, [string, string][]> }>

local function get_end_chunks(buf, row)
  local tick = vim.b[buf].changedtick
  local entry = end_line_cache[buf]
  if not entry or entry.tick ~= tick then
    entry = { tick = tick, rows = {} }
    end_line_cache[buf] = entry
  end
  local chunks = entry.rows[row]
  if not chunks then
    chunks = highlight_end_line(buf, row)
    entry.rows[row] = chunks
  end
  return chunks
end

local cur_leftcol = 0
local cur_win = 0

function M.setup()
  vim.o.foldtext = ""
  vim.o.foldmethod = "indent"
  vim.keymap.set("n", "<Tab>", "za", { silent = true, desc = "Toggle fold" })

  local function set_hl()
    api.nvim_set_hl(0, "RcFoldEllipsis", { link = "Comment", default = true })
  end
  set_hl()

  local group = api.nvim_create_augroup("rc.fold", { clear = true })
  api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_hl })
  api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(ev)
      local hl = vim.b[ev.buf].ts_highlight and vim.treesitter.highlighter.active[ev.buf]
      if hl then
        M.apply_provider(ev.buf, hl.tree:lang())
      end
    end,
  })
  api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
    group = group,
    callback = function(ev)
      end_line_cache[ev.buf] = nil
    end,
  })

  api.nvim_set_decoration_provider(ns, {
    on_win = function(_, win, buf)
      if not vim.wo[win].foldenable or vim.bo[buf].buftype ~= "" then
        return false
      end
      cur_win = win
      cur_leftcol = api.nvim_win_call(win, function()
        return vim.fn.winsaveview().leftcol
      end)
      return true
    end,
    on_line = function(_, win, buf, row)
      if win ~= cur_win then
        return
      end
      local lnum = row + 1
      local first_line
      local end_lnum, win_col = api.nvim_win_call(win, function()
        if vim.fn.foldclosed(lnum) ~= lnum then
          return 0, -1
        end
        local el = vim.fn.foldclosedend(lnum)
        if el <= lnum then
          return 0, -1
        end
        first_line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
        return el, vim.fn.strdisplaywidth(first_line) - cur_leftcol
      end)
      if end_lnum <= lnum or win_col < 0 then
        return
      end

      local vt = {
        { " ", "Folded" },
        { " ... ", "RcFoldEllipsis" },
        { " ", "Folded" },
      }
      local tail = get_end_chunks(buf, end_lnum - 1)
      for i = 1, #tail do
        vt[#vt + 1] = tail[i]
      end

      api.nvim_buf_set_extmark(buf, ns, row, 0, {
        virt_text = vt,
        virt_text_win_col = win_col,
        ephemeral = true,
        hl_mode = "combine",
      })
    end,
  })
end

return M
