--- Hooks for Neovim's native `:restart` (and `:mksession` in general).
---
--- * SessionWritePre/Post: temporarily hide special buffers (terminals, plugin UIs,
---   virtual `scheme://` buffers, rc.scratch) from `:mksession`, and restore them
---   afterwards so a cancelled `:qall` has no side effects.
--- * VimLeavePre/SessionLoadPost: tabs that held only special windows are restored
---   as empty `[No Name]` tabs; remember them before restart and close them after.
local M = {}

local pending_restore = nil ---@type { sessionoptions: string, bufs: table<integer, { buflisted: boolean, buftype: string }> }?

---@param buf integer
---@return boolean
local function is_special_buf(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  local bt = vim.bo[buf].buftype
  if bt == "help" then
    return false
  end
  if bt ~= "" then
    return true
  end
  if vim.b[buf].rc_scratch == true then
    return true
  end
  local name = vim.api.nvim_buf_get_name(buf)
  return name:match("^[%a][%w+.-]*://") ~= nil
end

---@param tab integer
---@return integer[]
local function list_normal_wins(tab)
  return vim.tbl_filter(function(win)
    return vim.api.nvim_win_get_config(win).relative == ""
  end, vim.api.nvim_tabpage_list_wins(tab))
end

---@param tab integer
---@return boolean
local function is_special_only_tab(tab)
  local wins = list_normal_wins(tab)
  if #wins == 0 then
    return false
  end
  for _, win in ipairs(wins) do
    if not is_special_buf(vim.api.nvim_win_get_buf(win)) then
      return false
    end
  end
  return true
end

---@param buf integer
---@return boolean
local function is_clean_empty_buf(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  if vim.bo[buf].buftype ~= "" or vim.api.nvim_buf_get_name(buf) ~= "" or vim.bo[buf].modified then
    return false
  end
  if vim.api.nvim_buf_is_loaded(buf) then
    if vim.api.nvim_buf_line_count(buf) ~= 1 then
      return false
    end
    if (vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or "") ~= "" then
      return false
    end
  end
  return true
end

local function meta_path()
  return vim.fs.joinpath(vim.fn.stdpath("state"), "restart-meta.json")
end

--- Undo everything done in SessionWritePre.
local function restore_write_state()
  local state = pending_restore
  if not state then
    return
  end
  pending_restore = nil

  local saved_ei = vim.o.eventignore
  vim.opt.eventignore:append("OptionSet")
  for buf, opts in pairs(state.bufs) do
    if vim.api.nvim_buf_is_valid(buf) then
      pcall(function()
        vim.bo[buf].buftype = opts.buftype
        vim.bo[buf].buflisted = opts.buflisted
      end)
    end
  end
  vim.o.eventignore = saved_ei
  vim.o.sessionoptions = state.sessionoptions
end

local function on_session_write_pre()
  if pending_restore then
    restore_write_state()
  end

  local saved_sessionoptions = vim.o.sessionoptions
  vim.opt.sessionoptions:remove({ "blank", "terminal" })

  local saved_ei = vim.o.eventignore
  vim.opt.eventignore:append("OptionSet")
  local bufs = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if is_special_buf(buf) then
      local bt = vim.bo[buf].buftype
      bufs[buf] = { buflisted = vim.bo[buf].buflisted, buftype = bt }
      vim.bo[buf].buflisted = false
      if bt == "nowrite" or bt == "" then
        -- `:mksession` skips windows of 'nofile' buffers
        vim.bo[buf].buftype = "nofile"
      end
    end
  end
  vim.o.eventignore = saved_ei

  pending_restore = { sessionoptions = saved_sessionoptions, bufs = bufs }
  -- fallback in case `:mksession` fails before SessionWritePost
  vim.schedule(restore_write_state)
end

local function on_vim_leave_pre()
  if vim.v.exitreason ~= "restart" then
    return
  end

  local tabs = vim.api.nvim_list_tabpages()
  local empty_tabs = {}
  for i, tab in ipairs(tabs) do
    if is_special_only_tab(tab) then
      table.insert(empty_tabs, i)
    end
  end

  local path = meta_path()
  if #empty_tabs > 0 then
    pcall(function()
      vim.fn.mkdir(vim.fn.stdpath("state"), "p")
      local data = vim.json.encode({ tab_count = #tabs, empty_tabs = empty_tabs, saved_at = os.time() })
      vim.fn.writefile({ data }, path)
    end)
  else
    pcall(vim.fs.rm, path, { force = true })
  end
end

--- Close tabs (given in descending order) that were restored as empty `[No Name]` tabs.
---@param indices integer[]
local function close_empty_tabs(indices)
  for _, tab_idx in ipairs(indices) do
    local tabs = vim.api.nvim_list_tabpages()
    if #tabs <= 1 then
      break
    end
    local tab = tabs[tab_idx]
    if tab then
      local wins = list_normal_wins(tab)
      local bufs = {}
      local closable = #wins > 0
      for _, win in ipairs(wins) do
        local buf = vim.api.nvim_win_get_buf(win)
        if not is_clean_empty_buf(buf) then
          closable = false
          break
        end
        table.insert(bufs, buf)
      end

      if closable then
        pcall(vim.cmd, tab_idx .. "tabclose")
        for _, buf in ipairs(bufs) do
          if vim.api.nvim_buf_is_valid(buf) and #vim.fn.win_findbuf(buf) == 0 and is_clean_empty_buf(buf) then
            pcall(vim.api.nvim_buf_delete, buf, { force = true })
          end
        end
      end
    end
  end
end

local function on_session_load_post()
  if vim.v.startreason ~= "restart" then
    return
  end

  -- NOTE: session files fire `doautoall SessionLoadPost`, so this runs once per buffer.
  -- The first call consumes the metadata; later calls find nothing.
  local path = meta_path()
  if vim.fn.filereadable(path) ~= 1 then
    return
  end
  local ok_read, lines = pcall(vim.fn.readfile, path)
  pcall(vim.fs.rm, path, { force = true })
  if not ok_read then
    return
  end

  local ok, meta = pcall(vim.json.decode, table.concat(lines, "\n"))
  if
    not ok
    or type(meta) ~= "table"
    or type(meta.empty_tabs) ~= "table"
    or type(meta.saved_at) ~= "number"
    or math.abs(os.time() - meta.saved_at) > 60
    or meta.tab_count ~= #vim.api.nvim_list_tabpages()
  then
    return
  end

  local indices = vim.tbl_filter(function(i)
    return type(i) == "number"
  end, meta.empty_tabs)
  table.sort(indices, function(a, b)
    return a > b
  end)

  -- `doautoall` temporarily switches window buffers while executing autocmds;
  -- closing tabs in the middle of that corrupts the restored layout.
  vim.schedule(function()
    close_empty_tabs(indices)
  end)
end

function M.setup()
  if vim.g.vscode then
    return
  end

  local group = vim.api.nvim_create_augroup("rc.restart", { clear = true })
  vim.api.nvim_create_autocmd("SessionWritePre", { group = group, callback = on_session_write_pre })
  vim.api.nvim_create_autocmd("SessionWritePost", { group = group, callback = restore_write_state })
  vim.api.nvim_create_autocmd("VimLeavePre", { group = group, callback = on_vim_leave_pre })
  vim.api.nvim_create_autocmd("SessionLoadPost", { group = group, callback = on_session_load_post })
end

return M
