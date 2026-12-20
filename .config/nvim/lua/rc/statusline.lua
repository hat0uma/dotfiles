local M = {}

local api = vim.api
local uv = vim.uv

local GIT_ICON = ""
local DIAG_ICONS = {
  error = "󰅚 ",
  warn = "󰀪 ",
  info = "󰋽 ",
  hint = "󰌶 ",
}
local OVERSEER_ICONS = {
  FAILURE = "󰅚 ",
  CANCELED = " ",
  SUCCESS = "󰄴 ",
  RUNNING = "󰑮 ",
}
local BROWSER_ICON = "󰖟 "
local BROWSER_LABEL_MAX = 60
local VIMA_BROWSER_EVENTS = {
  "VimaBrowserFocusChanged",
  "VimaBrowserTitleChanged",
  "VimaBrowserUrlChanged",
  "VimaBrowserHistoryChanged",
  "VimaBrowserClosed",
}
local SPINNER_FRAMES = {
  "⠋",
  "⠙",
  "⠹",
  "⠸",
  "⠼",
  "⠴",
  "⠦",
  "⠧",
  "⠇",
  "⠏",
}

-- Matches rose-pine-dawn + rosepine.lua overrides without requiring rose-pine at startup.
local default_palette = {
  bg = "#faf4ed",
  bg2 = "#fffaf3",
  fg = "#575279",
  yellow = "#ea9d34",
  cyan = "#56949f",
  darkblue = "#286983",
  green = "#6d8f89",
  orange = "#d7827e",
  purple = "#907aa9",
  magenta = "#d7827e",
  grey = "#9893a5",
  blue = "#56949f",
  red = "#b4637a",
  vimode_fg = "#faf4ed",
  vimode_override = {
    n = { color = "#d7827e" },
    v = { color = "#907aa9" },
    ["\22"] = { color = "#907aa9" },
    V = { color = "#907aa9" },
  },
}

-- Read the applied highlights so cached and interactive loads use the same colors.
local function daydream_palette()
  local function color(group, attr)
    local hl = api.nvim_get_hl(0, { name = group, link = false })
    return string.format("#%06x", hl[attr or "fg"])
  end
  local bg = color("Normal", "bg")
  local red, purple = color("Boolean"), color("Keyword")
  return {
    bg = bg,
    bg2 = color("CursorLine", "bg"),
    fg = color("Normal"),
    vimode_fg = bg,
    yellow = color("Special"),
    cyan = color("Constant"),
    green = color("Directory"),
    orange = color("Number"),
    purple = purple,
    magenta = red,
    grey = color("LineNr"),
    blue = color("SpecialKey"),
    red = red,
    n = red,
    v = purple,
    V = purple,
    ["\22"] = purple,
  }
end

local mode_defs = {
  n = { key = "n", alias = "NORMAL", hl = "RcStlModeNormal" },
  no = { key = "magenta", alias = "NORMAL", hl = "RcStlModeOp" },
  nov = { key = "magenta", alias = "NORMAL", hl = "RcStlModeOp" },
  noV = { key = "magenta", alias = "NORMAL", hl = "RcStlModeOp" },
  ["no\22"] = { key = "magenta", alias = "NORMAL", hl = "RcStlModeOp" },
  niI = { key = "n", alias = "NORMAL", hl = "RcStlModeNormal" },
  niR = { key = "n", alias = "NORMAL", hl = "RcStlModeNormal" },
  niV = { key = "n", alias = "NORMAL", hl = "RcStlModeNormal" },
  nt = { key = "red", alias = "TERMINAL", hl = "RcStlModeTerm" },
  ntT = { key = "red", alias = "TERMINAL", hl = "RcStlModeTerm" },
  i = { key = "fg", alias = "INSERT", hl = "RcStlModeInsert" },
  ic = { key = "yellow", alias = "INSERT", hl = "RcStlModeInsertComp" },
  ix = { key = "yellow", alias = "INSERT", hl = "RcStlModeInsertComp" },
  v = { key = "v", alias = "VISUAL", hl = "RcStlModeVisual" },
  ["\22"] = { key = "\22", alias = "V-BLOCK", hl = "RcStlModeVBlock" },
  V = { key = "V", alias = "V-LINE", hl = "RcStlModeVLine" },
  vs = { key = "v", alias = "VISUAL", hl = "RcStlModeVisual" },
  Vs = { key = "V", alias = "V-LINE", hl = "RcStlModeVLine" },
  ["\22s"] = { key = "\22", alias = "V-BLOCK", hl = "RcStlModeVBlock" },
  c = { key = "red", alias = "COMMAND", hl = "RcStlModeCommand" },
  cv = { key = "red", alias = "NORMAL", hl = "RcStlModeCommand" },
  ce = { key = "red", alias = "COMMAND", hl = "RcStlModeCommand" },
  s = { key = "orange", alias = "SELECT", hl = "RcStlModeSelect" },
  S = { key = "orange", alias = "S-LINE", hl = "RcStlModeSelect" },
  ["\19"] = { key = "orange", alias = "S-BLOCK", hl = "RcStlModeSelect" },
  R = { key = "purple", alias = "REPLACE", hl = "RcStlModeReplace" },
  Rc = { key = "purple", alias = "REPLACE", hl = "RcStlModeReplace" },
  Rx = { key = "purple", alias = "REPLACE", hl = "RcStlModeReplace" },
  Rv = { key = "purple", alias = "VIRTUAL", hl = "RcStlModeReplace" },
  Rvc = { key = "purple", alias = "VIRTUAL", hl = "RcStlModeReplace" },
  Rvx = { key = "purple", alias = "VIRTUAL", hl = "RcStlModeReplace" },
  r = { key = "cyan", alias = "HIT-ENTER", hl = "RcStlModeConfirm" },
  rm = { key = "cyan", alias = "--MORE", hl = "RcStlModeConfirm" },
  ["r?"] = { key = "cyan", alias = ":CONFIRM", hl = "RcStlModeConfirm" },
  ["!"] = { key = "red", alias = "SHELL", hl = "RcStlModeShell" },
  t = { key = "red", alias = "TERMINAL", hl = "RcStlModeTerm" },
}
-- Vima: a browser pane owns keyboard focus (not a Neovim mode, so kept out of mode_defs).
local browser_mode = { key = "cyan", alias = "BROWSER", hl = "RcStlModeBrowser" }

local active_palette = default_palette
local overseer_hls_ready = false
local name_cache = {}
local diag_cache = {}

local cc_processing = false
local cc_spinner_idx = 1
local cc_timer = nil

local function escape_stl(s)
  return (s:gsub("%%", "%%%%"))
end

local function redraw_status()
  if vim.v.exiting == vim.NIL then
    pcall(vim.cmd.redrawstatus, { bang = true })
  end
end

local function stop_cc_timer()
  if cc_timer then
    if not cc_timer:is_closing() then
      cc_timer:stop()
      cc_timer:close()
    end
    cc_timer = nil
  end
end

local function start_cc_timer()
  if cc_timer then
    return
  end
  local timer = uv.new_timer()
  if not timer then
    return
  end
  cc_timer = timer
  timer:start(
    120,
    120,
    vim.schedule_wrap(function()
      if not cc_processing then
        stop_cc_timer()
        return
      end
      cc_spinner_idx = (cc_spinner_idx % #SPINNER_FRAMES) + 1
      redraw_status()
    end)
  )
end

local function mode_bg(palette, key)
  local override = palette.vimode_override and palette.vimode_override[key]
  if override and override.color then
    return override.color
  end
  return palette[key] or palette.fg
end

local function refresh_highlights(palette)
  active_palette = palette
  overseer_hls_ready = false

  local set_hl = api.nvim_set_hl
  set_hl(0, "RcStlMain", { fg = palette.fg, bg = palette.bg })
  set_hl(0, "RcStlBranch", { fg = palette.fg, bg = palette.bg2 })
  set_hl(0, "RcStlLoc", { fg = palette.bg, bg = palette.fg })
  set_hl(0, "RcStlRecording", { fg = "#ff9e64", bg = palette.bg })
  -- lualine_y inherits the "b" section background (bg2)
  local diag_bg = palette.bg2 or palette.bg
  set_hl(0, "RcStlDiagError", { fg = palette.red, bg = diag_bg })
  set_hl(0, "RcStlDiagWarn", { fg = palette.yellow, bg = diag_bg })
  set_hl(0, "RcStlDiagInfo", { fg = palette.green, bg = diag_bg })
  set_hl(0, "RcStlDiagHint", { fg = palette.blue, bg = diag_bg })

  local seen = {}
  for _, def in pairs(mode_defs) do
    if not seen[def.hl] then
      seen[def.hl] = true
      set_hl(0, def.hl, {
        fg = palette.vimode_fg or palette.bg,
        bg = mode_bg(palette, def.key),
        bold = true,
      })
    end
  end
  set_hl(0, browser_mode.hl, {
    fg = palette.vimode_fg or palette.bg,
    bg = mode_bg(palette, browser_mode.key),
    bold = true,
  })
end

local function ensure_overseer_hls()
  if overseer_hls_ready then
    return
  end
  overseer_hls_ready = true
  local fallbacks = {
    FAILURE = active_palette.red,
    CANCELED = active_palette.grey,
    SUCCESS = active_palette.green,
    RUNNING = active_palette.yellow,
  }
  for status, fb in pairs(fallbacks) do
    local ok, hl = pcall(api.nvim_get_hl, 0, { name = "Overseer" .. status, link = false })
    local fg = (ok and hl and hl.fg) or fb
    api.nvim_set_hl(0, "RcStlOverseer" .. status, { fg = fg, bg = active_palette.bg })
  end
end

local function compute_buf_name(buf)
  local raw = api.nvim_buf_get_name(buf)
  if raw == "" then
    return "[NONAME]"
  end
  local path = vim.fn.fnamemodify(vim.fn.simplify(raw), ":~:."):gsub("\\", "/")
  local cached = escape_stl(path)
  name_cache[buf] = cached
  return cached
end

local function format_diagnostics(buf)
  if not package.loaded["vim.diagnostic"] then
    return ""
  end
  local ok, counts = pcall(vim.diagnostic.count, buf)
  if not ok or type(counts) ~= "table" then
    return ""
  end
  local sev = vim.diagnostic.severity
  local parts = {}
  -- Like lualine: padding/separator spaces take the colour of the preceding item.
  local function add(hl, icon, n)
    if n > 0 then
      parts[#parts + 1] = "%#" .. hl .. "#" .. (#parts == 0 and " " or "") .. icon .. n .. " "
    end
  end
  add("RcStlDiagError", DIAG_ICONS.error, counts[sev.ERROR] or 0)
  add("RcStlDiagWarn", DIAG_ICONS.warn, counts[sev.WARN] or 0)
  add("RcStlDiagInfo", DIAG_ICONS.info, counts[sev.INFO] or 0)
  add("RcStlDiagHint", DIAG_ICONS.hint, counts[sev.HINT] or 0)
  return table.concat(parts)
end

-- Branch of the cwd repo for unnamed buffers (lualine "branch" fell back to the cwd there).
-- Reads .git/HEAD directly (no subprocess); cached per cwd.
local cwd_branch_cache = nil ---@type {cwd:string, head:string}?

local function read_file(path)
  local fd = uv.fs_open(path, "r", 438)
  if not fd then
    return nil
  end
  local stat = uv.fs_fstat(fd)
  local data = stat and uv.fs_read(fd, stat.size, 0)
  uv.fs_close(fd)
  return data
end

local function cwd_branch()
  local cwd = uv.cwd() or ""
  if cwd_branch_cache and cwd_branch_cache.cwd == cwd then
    return cwd_branch_cache.head
  end
  local head = ""
  local dotgit = vim.fs.find(".git", { upward = true, path = cwd, limit = 1 })[1]
  if dotgit then
    local gitdir = dotgit
    local st = uv.fs_stat(dotgit)
    if st and st.type == "file" then
      local link = (read_file(dotgit) or ""):match("gitdir:%s*(.-)%s*$")
      if link and link ~= "" then
        local absolute = link:match("^%a:[/\\]") or link:sub(1, 1) == "/"
        gitdir = absolute and link or vim.fs.joinpath(vim.fs.dirname(dotgit), link)
      end
    end
    local content = read_file(vim.fs.joinpath(gitdir, "HEAD")) or ""
    head = content:match("^ref:%s*refs/heads/(.-)%s*$") or content:match("^ref:%s*(.-)%s*$") or content:sub(1, 7)
  end
  cwd_branch_cache = { cwd = cwd, head = head }
  return head
end

local function buf_branch(buf)
  local gs = vim.b[buf].gitsigns_status_dict
  if type(gs) == "table" and type(gs.head) == "string" and gs.head ~= "" then
    return gs.head
  end
  if api.nvim_buf_get_name(buf) == "" then
    return cwd_branch()
  end
  return ""
end

-- Same as lualine's "location": line('.') and charcol('.') (character index, not the
-- virtual column, so tabs / wide chars count as 1; and 1:1 in an empty buffer).
local function location(win)
  local line = api.nvim_win_get_cursor(win)[1]
  local col = vim.fn.charcol(".", win)
  return string.format("%3d:%-2d", line, col)
end

local function overseer_section()
  local task_list = package.loaded["overseer.task_list"]
  local constants = package.loaded["overseer.constants"]
  if not task_list or not constants then
    return ""
  end
  local tasks = task_list.list_tasks({ include_ephemeral = true })
  if #tasks == 0 then
    return ""
  end
  local counts = {}
  for _, task in ipairs(tasks) do
    counts[task.status] = (counts[task.status] or 0) + 1
  end
  ensure_overseer_hls()
  local pieces = {}
  for _, status in ipairs(constants.STATUS.values) do
    local n = counts[status]
    local icon = OVERSEER_ICONS[status]
    if icon and n and n > 0 then
      pieces[#pieces + 1] = "%#RcStlOverseer" .. status .. "#" .. icon .. n
    end
  end
  if #pieces == 0 then
    return ""
  end
  return " " .. table.concat(pieces, " ") .. " "
end

-- Vima browser panes. Never require() vima: only peek at the module once Vima loaded it.
local function vima_browser()
  if not vim.g.vima then
    return nil
  end
  local mod = package.loaded["vima.browser"]
  return type(mod) == "table" and mod or nil
end

local function browser_call(mod, fn, ...)
  local f = mod and mod[fn]
  if type(f) ~= "function" then
    return nil
  end
  local ok, res = pcall(f, ...)
  return ok and res or nil
end

-- True while a Vima browser (not Neovim) has keyboard focus.
local function browser_has_focus(buf)
  local mod = vima_browser()
  if mod and type(mod.focused) == "function" then
    return browser_call(mod, "focused") ~= nil
  end
  return vim.b[buf].vima_browser_focused == true
end

local function nonempty(s)
  return type(s) == "string" and s ~= "" and s or nil
end

-- { label, state } for a Vima browser proxy buffer, nil for ordinary buffers.
local function browser_status(buf)
  if not vim.g.vima then
    return nil
  end
  local bid = vim.b[buf].vima_browser_id
  if bid == nil then
    return nil
  end
  local info = browser_call(vima_browser(), "get", bid)
  info = type(info) == "table" and info or {}

  local label = nonempty(info.title) or nonempty(info.url) or ("vima://browser/" .. tostring(bid))
  label = label:gsub("[%c]", " ")
  if vim.fn.strchars(label) > BROWSER_LABEL_MAX then
    label = vim.fn.strcharpart(label, 0, BROWSER_LABEL_MAX - 1) .. "…"
  end

  local focused = info.focused
  if focused == nil then
    focused = vim.b[buf].vima_browser_focused == true
  end
  local state = focused and "WEB" or "VIM"
  local zoom = tonumber(info.zoom)
  if zoom then
    -- Accept both a factor (1.25) and a percentage (125).
    local pct = math.floor((zoom <= 10 and zoom * 100 or zoom) + 0.5)
    if pct ~= 100 then
      state = pct .. "%% " .. state
    end
  end
  return { label = BROWSER_ICON .. escape_stl(label), state = state }
end

local function resolve_mode(mode_code)
  return mode_defs[mode_code] or mode_defs[mode_code:sub(1, 1)] or mode_defs.n
end

function M.render()
  local stl_win = tonumber(vim.g.statusline_winid) or 0
  local cur_win = api.nvim_get_current_win()
  if stl_win ~= 0 and stl_win ~= cur_win then
    local buf = api.nvim_win_get_buf(stl_win)
    local web = browser_status(buf)
    if web then
      return "%#RcStlMain# " .. web.label .. " %=" .. web.state .. " "
    end
    local name = name_cache[buf] or compute_buf_name(buf)
    return "%#RcStlMain# " .. name .. " %=" .. location(stl_win) .. " "
  end

  local buf = api.nvim_win_get_buf(cur_win)
  local mode
  if vim.g.vima and browser_has_focus(buf) then
    mode = browser_mode
  else
    mode = resolve_mode(api.nvim_get_mode().mode)
  end
  local web = browser_status(buf)

  local out = {
    "%",
    "#",
    mode.hl,
    "# ",
    mode.alias,
    " ",
  }

  local head = buf_branch(buf)
  if head ~= "" then
    out[#out + 1] = "%#RcStlBranch# " .. GIT_ICON .. " " .. escape_stl(head) .. " "
  end

  if web then
    out[#out + 1] = "%#RcStlMain# " .. web.label .. " "
  else
    local name = name_cache[buf] or compute_buf_name(buf)
    local modified = (vim.bo[buf].modifiable and vim.bo[buf].modified) and "*" or ""
    out[#out + 1] = "%#RcStlMain# " .. name .. modified .. " "
  end

  if vim.o.cmdheight == 0 then
    local reg = vim.fn.reg_recording()
    if reg ~= "" then
      out[#out + 1] = "%#RcStlRecording# recording @" .. escape_stl(reg) .. " "
    end
  end

  out[#out + 1] = "%#RcStlMain#%="

  local os_part = overseer_section()
  if os_part ~= "" then
    out[#out + 1] = os_part
  end

  if cc_processing then
    out[#out + 1] = "%#RcStlMain# " .. SPINNER_FRAMES[cc_spinner_idx] .. " CodeCompanion Requesting... "
  end

  local diag_part = diag_cache[buf]
  if diag_part == nil then
    diag_part = format_diagnostics(buf)
    diag_cache[buf] = diag_part
  end
  if diag_part ~= "" then
    out[#out + 1] = diag_part
  end

  out[#out + 1] = "%#RcStlLoc# " .. (web and web.state or location(cur_win)) .. " "
  return table.concat(out)
end

function M.setup()
  refresh_highlights(vim.g.colors_name == "daydream" and daydream_palette() or default_palette)

  local group = api.nvim_create_augroup("rc.statusline", { clear = true })

  api.nvim_create_autocmd({ "BufEnter", "BufFilePost", "BufWritePost", "DirChanged" }, {
    group = group,
    callback = function(ev)
      if ev.event == "DirChanged" then
        name_cache = {}
        cwd_branch_cache = nil
      elseif ev.buf and api.nvim_buf_is_valid(ev.buf) then
        compute_buf_name(ev.buf)
      end
    end,
  })

  api.nvim_create_autocmd({ "DiagnosticChanged", "InsertLeave" }, {
    group = group,
    callback = function(ev)
      if not package.loaded["vim.diagnostic"] then
        return
      end
      local m = api.nvim_get_mode().mode
      if m:sub(1, 1) == "i" and ev.event == "DiagnosticChanged" then
        return
      end
      local buf = (ev.buf and api.nvim_buf_is_valid(ev.buf)) and ev.buf or api.nvim_get_current_buf()
      diag_cache[buf] = format_diagnostics(buf)
      redraw_status()
    end,
  })

  api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
    group = group,
    callback = function(ev)
      name_cache[ev.buf] = nil
      diag_cache[ev.buf] = nil
    end,
  })

  api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
    group = group,
    callback = function()
      vim.schedule(redraw_status)
    end,
  })

  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "GitSignsUpdate",
    callback = function()
      cwd_branch_cache = nil
      vim.schedule(redraw_status)
    end,
  })

  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "CodeCompanionRequest*",
    callback = function(ev)
      if ev.match == "CodeCompanionRequestStarted" then
        cc_processing = true
        cc_spinner_idx = 1
        start_cc_timer()
        redraw_status()
      elseif ev.match == "CodeCompanionRequestFinished" then
        cc_processing = false
        stop_cc_timer()
        redraw_status()
      end
    end,
  })

  if vim.g.vima then
    api.nvim_create_autocmd("User", {
      group = group,
      pattern = VIMA_BROWSER_EVENTS,
      callback = function()
        vim.schedule(redraw_status)
      end,
    })
  end

  api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      if vim.g.colors_name == "daydream" then
        refresh_highlights(daydream_palette())
        return
      end
      local ok, cs = pcall(require, "plugins.colorscheme")
      if ok and cs and type(cs.get_statusline_palette) == "function" then
        local ok_pal, pal = pcall(cs.get_statusline_palette)
        if ok_pal and type(pal) == "table" then
          refresh_highlights(pal)
          return
        end
      end
      refresh_highlights(default_palette)
    end,
  })

  api.nvim_create_autocmd("FocusGained", {
    group = group,
    callback = function()
      cwd_branch_cache = nil
    end,
  })

  api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = stop_cc_timer,
  })

  vim.o.statusline = "%!v:lua.rc.statusline.render()"
end

return M
