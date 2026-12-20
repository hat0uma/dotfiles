-- scrren to string
---@param winid integer
---@return string
local function screen_to_string(winid)
  local first_line = vim.fn.line("w0", winid)
  local first_col = vim.fn.col({ first_line, "w0" }, winid)
  if not first_line or not first_col then
    error(first_line, first_col)
  end

  local screen = {} --- @type string[]
  local screenpos = vim.fn.screenpos(winid, first_line, first_col)
  for i = 0, vim.api.nvim_win_get_height(winid) - 1 do
    local line = {}
    for j = 0, vim.api.nvim_win_get_width(winid) - 1 do
      local c = vim.fn.screenstring(i + screenpos.row, j + screenpos.col)
      table.insert(line, c)
    end
    table.insert(screen, table.concat(line, ""))
  end
  return table.concat(screen, "\n")
end

local function region_to_text(region)
  local text = ""
  local maxcol = vim.v.maxcol
  for line, cols in vim.spairs(region) do
    local endcol = cols[2] == maxcol and -1 or cols[2]
    local chunk = vim.api.nvim_buf_get_text(0, line, cols[1], line, endcol, {})[1]
    text = ("%s%s\n"):format(text, chunk)
  end
  return text
end

local function get_visual_selection()
  local r = vim.region(0, "'<", "'>", vim.fn.visualmode(), true)
  return region_to_text(r)
end

local modules = {
  toys = "rc.toys.init",
  git = "rc.git",
  img = "rc.img",
  path = "rc.path",
  project = "rc.project",
  projectrc = "rc.projectrc",
  editor = "rc.editor",
  scratch = "rc.scratch",
  sys = "rc.sys",
  curcenter = "rc.curcenter",
  terminal = "rc.terminal",
  winbar = "rc.winbar",
  ambiwidth = "rc.ambiwidth",
  treesitter = "rc.treesitter",
  colorscheme_cache = "rc.colorscheme_cache",
  fold = "rc.fold",
  lint = "rc.lint",
  lsp = "rc.lsp",
  statuscol = "rc.statuscol",
  statusline = "rc.statusline",
  operator_textobj = "rc.operator_textobj",
}

local M = {
  screen_to_string = screen_to_string,
  region_to_text = region_to_text,
  get_visual_selection = get_visual_selection,
}

-- Static declarations for language servers. Runtime access goes through __index.
if false then
  _G.rc = M
  M.toys = require("rc.toys")
  M.git = require("rc.git")
  M.img = require("rc.img")
  M.path = require("rc.path")
  M.project = require("rc.project")
  M.projectrc = require("rc.projectrc")
  M.editor = require("rc.editor")
  M.scratch = require("rc.scratch")
  M.sys = require("rc.sys")
  M.curcenter = require("rc.curcenter")
  M.terminal = require("rc.terminal")
  M.winbar = require("rc.winbar")
  M.ambiwidth = require("rc.ambiwidth")
  M.treesitter = require("rc.treesitter")
  M.colorscheme_cache = require("rc.colorscheme_cache")
  M.fold = require("rc.fold")
  M.lint = require("rc.lint")
  M.lsp = require("rc.lsp")
  M.statuscol = require("rc.statuscol")
  M.statusline = require("rc.statusline")
  M.operator_textobj = require("rc.operator_textobj")
end

return setmetatable(M, {
  __index = function(self, key)
    local module = modules[key]
    if module then
      local value = require(module)
      rawset(self, key, value)
      return value
    end
  end,
})
