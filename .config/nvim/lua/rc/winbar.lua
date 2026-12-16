local M = {}

local api = vim.api

--- @class WinbarItem
--- @field hlgroup string
--- @field text string

--- @param item WinbarItem
--- @return string
local function winbar_item(item)
  return "%#" .. item.hlgroup .. "#" .. item.text .. "%*"
end

local function blend_color(fg, bg, alpha)
  if type(fg) ~= "number" or type(bg) ~= "number" then
    return fg
  end
  local fr, fg_g, fb = math.floor(fg / 65536) % 256, math.floor(fg / 256) % 256, fg % 256
  local br, bg_g, bb = math.floor(bg / 65536) % 256, math.floor(bg / 256) % 256, bg % 256
  local r = math.floor(fr * alpha + br * (1 - alpha) + 0.5)
  local g = math.floor(fg_g * alpha + bg_g * (1 - alpha) + 0.5)
  local b = math.floor(fb * alpha + bb * (1 - alpha) + 0.5)
  return r * 65536 + g * 256 + b
end

local function get_hl(name)
  local ok, hl = pcall(api.nvim_get_hl, 0, { name = name, link = false })
  return (ok and type(hl) == "table") and hl or {}
end

local function refresh_highlights()
  local normal = get_hl("Normal")
  local winbar = get_hl("WinBar")
  local winbar_nc = get_hl("WinBarNC")
  local title = get_hl("Title")
  local comment = get_hl("Comment")

  local active_bg = winbar.bg or normal.bg
  local nc_bg = winbar_nc.bg or active_bg
  local text_fg = normal.fg or winbar.fg
  local accent_fg = title.fg or text_fg
  local muted_fg = comment.fg or winbar_nc.fg or text_fg

  local disabled_active = blend_color(muted_fg, active_bg, 0.25)
  local disabled_nc = blend_color(muted_fg, nc_bg, 0.25)
  local sep_active = blend_color(muted_fg, active_bg, 0.35)
  local sep_nc = blend_color(muted_fg, nc_bg, 0.35)

  api.nvim_set_hl(0, "RcWinbarNavActive", { fg = text_fg, bg = active_bg, bold = true })
  api.nvim_set_hl(0, "RcWinbarNavActiveNC", { fg = winbar.fg or text_fg, bg = nc_bg, bold = true })
  api.nvim_set_hl(0, "RcWinbarNavDisabled", { fg = disabled_active, bg = active_bg })
  api.nvim_set_hl(0, "RcWinbarNavDisabledNC", { fg = disabled_nc, bg = nc_bg })
  api.nvim_set_hl(0, "RcWinbarIcon", { fg = accent_fg, bg = active_bg })
  api.nvim_set_hl(0, "RcWinbarIconNC", { fg = accent_fg, bg = nc_bg })
  api.nvim_set_hl(0, "RcWinbarTitle", { fg = text_fg, bg = active_bg, bold = true })
  api.nvim_set_hl(0, "RcWinbarTitleNC", { fg = winbar.fg or text_fg, bg = nc_bg })
  api.nvim_set_hl(0, "RcWinbarUrl", { fg = muted_fg, bg = active_bg })
  api.nvim_set_hl(0, "RcWinbarUrlNC", { fg = muted_fg, bg = nc_bg })
  api.nvim_set_hl(0, "RcWinbarSep", { fg = sep_active, bg = active_bg })
  api.nvim_set_hl(0, "RcWinbarSepNC", { fg = sep_nc, bg = nc_bg })
end

local function oil_location(_win, buf)
  local dir = api.nvim_buf_call(buf, function()
    return require("oil").get_current_dir() or ""
  end)
  return winbar_item({
    text = dir,
    hlgroup = "Comment",
  })
end

local function escape_stl(s)
  return (s:gsub("%%", "%%%%"))
end

local function clean_text(s, max_width)
  s = s:gsub("[%c]", " ")
  if max_width and vim.fn.strdisplaywidth(s) > max_width then
    local target = math.max(1, max_width - 1)
    local lo, hi = 0, vim.fn.strchars(s)
    while lo < hi do
      local mid = math.floor((lo + hi + 1) / 2)
      if vim.fn.strdisplaywidth(vim.fn.strcharpart(s, 0, mid)) <= target then
        lo = mid
      else
        hi = mid - 1
      end
    end
    s = vim.fn.strcharpart(s, 0, lo) .. "…"
  end
  return escape_stl(s)
end

local function vima_browser_winbar(win, buf)
  local bid = vim.b[buf].vima_browser_id
  if bid == nil then
    return ""
  end

  local info = {}
  local mod = vim.g.vima and package.loaded["vima.browser"]
  if type(mod) == "table" and type(mod.get) == "function" then
    local ok, res = pcall(mod.get, bid)
    if ok and type(res) == "table" then
      info = res
    end
  end

  local active_win = tonumber(vim.g.actual_curwin) or api.nvim_get_current_win()
  local suffix = (win == active_win) and "" or "NC"

  local back_hl = (info.can_go_back and "RcWinbarNavActive" or "RcWinbarNavDisabled") .. suffix
  local fwd_hl = (info.can_go_forward and "RcWinbarNavActive" or "RcWinbarNavDisabled") .. suffix
  local sep_hl = "RcWinbarSep" .. suffix
  local icon_hl = "RcWinbarIcon" .. suffix
  local title_hl = "RcWinbarTitle" .. suffix
  local url_hl = "RcWinbarUrl" .. suffix

  -- Nerd Font icons are 1 cell in Neovim but draw wider than 1 cell, so pad with 2-3 spaces.
  local parts = {
    "  ",
    winbar_item({ text = "󰁍", hlgroup = back_hl }),
    "   ",
    winbar_item({ text = "󰁔", hlgroup = fwd_hl }),
    "   ",
    winbar_item({ text = "│", hlgroup = sep_hl }),
    "   ",
    winbar_item({ text = "󰖟", hlgroup = icon_hl }),
    "  ",
  }

  local win_w = api.nvim_win_is_valid(win) and api.nvim_win_get_width(win) or vim.o.columns
  local prefix_w = 19 -- "  󰁍   󰁔   │   󰖟  " + trailing space
  local avail = math.max(8, win_w - prefix_w)

  local title = type(info.title) == "string" and info.title ~= "" and info.title or nil
  local url = type(info.url) == "string" and info.url ~= "" and info.url or nil
  if title then
    local max_title = math.min(40, avail)
    local title_str = clean_text(title, max_title)
    parts[#parts + 1] = winbar_item({ text = title_str, hlgroup = title_hl })
    if url and url ~= title then
      local title_w = vim.fn.strdisplaywidth(title_str:gsub("%%%%", "%%"))
      local rem = avail - title_w - 3
      if rem >= 12 then
        parts[#parts + 1] = "   "
        parts[#parts + 1] = winbar_item({ text = clean_text(url, math.min(60, rem)), hlgroup = url_hl })
      end
    end
  elseif url then
    parts[#parts + 1] = winbar_item({ text = clean_text(url, math.min(70, avail)), hlgroup = title_hl })
  else
    parts[#parts + 1] = winbar_item({ text = clean_text("vima://browser/" .. tostring(bid), avail), hlgroup = url_hl })
  end

  parts[#parts + 1] = " "
  return table.concat(parts)
end

local config = {
  default = function(_win, buf)
    local navic = package.loaded["nvim-navic"]
    if navic and navic.is_available and navic.is_available(buf) then
      return navic.get_location({}, buf)
    end
    return ""
  end,
  ft = {
    oil = oil_location,
    trouble = function()
      return require("plugins.trouble").winbar()
    end,
    ["vima-browser"] = vima_browser_winbar,
  },
}

function M.provider()
  local win = tonumber(vim.g.statusline_winid) or api.nvim_get_current_win()
  local buf = api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) or api.nvim_get_current_buf()
  local ft = vim.bo[buf].filetype
  if config.ft[ft] then
    return config.ft[ft](win, buf)
  else
    return config.default(win, buf)
  end
end

function M.setup()
  refresh_highlights()
  local group = api.nvim_create_augroup("rc.winbar", { clear = true })
  api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = refresh_highlights,
  })
  vim.go.winbar = "%{%v:lua.rc.winbar.provider()%}"
end

return M
