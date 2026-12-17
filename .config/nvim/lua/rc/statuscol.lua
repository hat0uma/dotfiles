local M = {}

local api = vim.api

local FOLD_OPEN = " "
local FOLD_CLOSE = " "
local EMPTY_2 = "  "

local diag_nss = {} ---@type integer[]
local git_nss = {} ---@type integer[]
local nss_dirty = true

local function refresh_namespaces()
  nss_dirty = false
  diag_nss = {}
  git_nss = {}
  for name, id in pairs(api.nvim_get_namespaces()) do
    if name:find("diagnostic", 1, true) then
      diag_nss[#diag_nss + 1] = id
    elseif name:find("gitsign", 1, true) then
      git_nss[#git_nss + 1] = id
    end
  end
end

---@param buf integer
---@param row integer
---@param nss integer[]
---@return string
local function sign_segment(buf, row, nss)
  if #nss == 0 then
    return EMPTY_2
  end
  local best_text = nil
  local best_hl = nil
  local best_prio = -1
  for i = 1, #nss do
    local marks = api.nvim_buf_get_extmarks(buf, nss[i], { row, 0 }, { row, -1 }, {
      type = "sign",
      details = true,
    })
    for j = 1, #marks do
      local d = marks[j][4]
      if d and d.sign_text then
        local prio = d.priority or 0
        if prio >= best_prio then
          best_prio = prio
          best_text = d.sign_text
          best_hl = d.sign_hl_group
        end
      end
    end
  end
  if not best_text then
    return EMPTY_2
  end
  local escaped = best_text:gsub("%%", "%%%%")
  if best_hl and best_hl ~= "" then
    return "%#" .. best_hl .. "#" .. escaped .. "%*"
  end
  return escaped
end

---@param win integer
---@param lnum integer
---@return string
local function fold_segment(win, lnum)
  local fc = vim.wo[win].foldcolumn
  if fc == "0" or fc == "" then
    return ""
  end
  if vim.v.virtnum ~= 0 then
    return EMPTY_2
  end
  if vim.fn.foldclosed(lnum) == lnum then
    return "%#FoldColumn#" .. FOLD_CLOSE .. "%*"
  end
  local fl = vim.fn.foldlevel(lnum)
  if fl > 0 and fl > vim.fn.foldlevel(lnum - 1) then
    return "%#FoldColumn#" .. FOLD_OPEN .. "%*"
  end
  return EMPTY_2
end

function M.render()
  local win = vim.g.statusline_winid
  local wo = vim.wo[win]
  local nu = wo.number
  local rnu = wo.relativenumber
  if not nu and not rnu then
    return ""
  end

  if nss_dirty then
    refresh_namespaces()
  end

  local buf = api.nvim_win_get_buf(win)
  local lnum = vim.v.lnum
  local row = lnum - 1
  local virtnum = vim.v.virtnum

  local diag = virtnum == 0 and sign_segment(buf, row, diag_nss) or EMPTY_2

  local num = ""
  if virtnum == 0 then
    local relnum = vim.v.relnum
    if nu and (not rnu or relnum == 0) then
      num = tostring(lnum)
    else
      num = tostring(relnum)
    end
  end

  local git = virtnum == 0 and sign_segment(buf, row, git_nss) or EMPTY_2
  local fold = fold_segment(win, lnum)

  return diag .. "%=" .. num .. " " .. git .. fold
end

function M.setup()
  local group = api.nvim_create_augroup("rc.statuscol", { clear = true })
  api.nvim_create_autocmd({ "DiagnosticChanged", "LspAttach", "BufEnter" }, {
    group = group,
    callback = function()
      nss_dirty = true
    end,
  })
  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "GitSignsUpdate",
    callback = function()
      nss_dirty = true
    end,
  })
  vim.o.statuscolumn = "%!v:lua.rc.statuscol.render()"
end

return M
