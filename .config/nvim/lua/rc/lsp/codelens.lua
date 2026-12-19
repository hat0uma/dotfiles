--- Lightweight LSP CodeLens renderer.
--- Unlike `vim.lsp.codelens`, virtual lines are aligned to the line's indentation
--- instead of `lens.range.start.character` (Roslyn points that at the symbol name).
local M = {}

local api = vim.api
local uv = vim.uv

local DEBOUNCE_MS = 150
local ERR_CANCELLED = -32800
local ERR_CONTENT_MODIFIED = -32801

---@class rc.lsp.codelens.RowLenses
---@field lenses lsp.CodeLens[]
---@field rendered_seq integer?
---@field resolving table<integer, boolean> true: in flight, false: failed

---@class rc.lsp.codelens.State
---@field ns integer
---@field row_lenses table<integer, rc.lsp.codelens.RowLenses>
---@field seq integer
---@field tick integer?
---@field pending_reqs table<integer, true>
---@field timer uv.uv_timer_t?

---@type table<integer, table<integer, rc.lsp.codelens.State>>
local buf_state = {}
---@type table<integer, integer>
local namespaces = {}
local initialized = false

---@param client_id integer
local function get_ns(client_id)
  namespaces[client_id] = namespaces[client_id] or api.nvim_create_namespace("rc.lsp.codelens:" .. client_id)
  return namespaces[client_id]
end

--- Display width of the leading whitespace of `row` (0-based).
---@param bufnr integer
---@param row integer
---@return integer
function M.line_indent_width(bufnr, row)
  local line = api.nvim_buf_get_lines(bufnr, row, row + 1, false)[1] or ""
  local ws = line:match("^([ \t]*)")
  if not ws:find("\t", 1, true) then
    return #ws
  end
  local ts = vim.bo[bufnr].tabstop
  local col = 0
  for c in ws:gmatch(".") do
    col = c == "\t" and col + (ts - (col % ts)) or col + 1
  end
  return col
end

---@param err? lsp.ResponseError
local function is_ignorable(err)
  return err ~= nil and (err.code == ERR_CANCELLED or err.code == ERR_CONTENT_MODIFIED)
end

---@param state rc.lsp.codelens.State
---@param client_id integer
local function cancel(state, client_id)
  if state.timer then
    state.timer:stop()
    state.timer:close()
    state.timer = nil
  end
  local client = vim.lsp.get_client_by_id(client_id)
  if client then
    for req_id in pairs(state.pending_reqs) do
      pcall(client.cancel_request, client, req_id)
    end
  end
  state.pending_reqs = {}
  -- Cancelled resolves must be re-issued on the next render.
  for _, rl in pairs(state.row_lenses) do
    for i, v in pairs(rl.resolving) do
      if v == true then
        rl.resolving[i] = nil
      end
    end
  end
end

---@param bufnr integer
---@param client_id integer
---@param state rc.lsp.codelens.State
---@param row integer
local function render_row(bufnr, client_id, state, row)
  if not api.nvim_buf_is_loaded(bufnr) or row < 0 or row >= api.nvim_buf_line_count(bufnr) then
    return
  end
  local row_lenses = state.row_lenses[row]
  if not row_lenses or row_lenses.rendered_seq == state.seq or vim.b[bufnr].changedtick ~= state.tick then
    return
  end
  local client = vim.lsp.get_client_by_id(client_id)
  if not client then
    return
  end

  local provider = client.server_capabilities.codeLensProvider
  local can_resolve = type(provider) == "table" and provider.resolveProvider == true
  local indent = M.line_indent_width(bufnr, row)
  local virt_text = {} ---@type [string, string][]
  if indent > 0 then
    virt_text[1] = { string.rep(" ", indent), "LspCodeLensSeparator" }
  end
  local n_prefix = #virt_text
  local has_unresolved = false

  for i, lens in ipairs(row_lenses.lenses) do
    if lens.command then
      if lens.command.title and lens.command.title ~= "" then
        vim.list_extend(virt_text, { { lens.command.title, "LspCodeLens" }, { " | ", "LspCodeLensSeparator" } })
      end
    elseif can_resolve and row_lenses.resolving[i] ~= false then
      has_unresolved = true
      if not row_lenses.resolving[i] then
        row_lenses.resolving[i] = true
        local req_seq = state.seq
        local ok, req_id
        ok, req_id = client:request("codeLens/resolve", lens, function(err, resolved)
          if req_id then
            state.pending_reqs[req_id] = nil
          end
          if not api.nvim_buf_is_loaded(bufnr) or state.seq ~= req_seq or state.row_lenses[row] ~= row_lenses then
            return
          end
          if err or not resolved then
            if err and not is_ignorable(err) then
              vim.lsp.log.warn("rc.lsp.codelens: codeLens/resolve", err)
            end
            row_lenses.resolving[i] = false
          else
            row_lenses.lenses[i] = resolved
            row_lenses.resolving[i] = nil
          end
          row_lenses.rendered_seq = nil
          render_row(bufnr, client_id, state, row)
        end, bufnr)
        if ok and req_id then
          state.pending_reqs[req_id] = true
        else
          row_lenses.resolving[i] = false
        end
      end
    end
  end

  row_lenses.rendered_seq = state.seq
  local has_titles = #virt_text > n_prefix
  local had_extmark = #api.nvim_buf_get_extmarks(bufnr, state.ns, { row, 0 }, { row, -1 }, { limit = 1 }) > 0
  if has_unresolved and had_extmark then
    -- Keep the previous virtual line until resolve finishes (avoids flicker).
    return
  end
  api.nvim_buf_clear_namespace(bufnr, state.ns, row, row + 1)
  if has_titles then
    table.remove(virt_text) -- trailing separator
  elseif has_unresolved then
    -- Placeholder keeps the layout stable until resolve finishes.
    table.insert(virt_text, { "", "LspCodeLens" })
  else
    return
  end
  api.nvim_buf_set_extmark(bufnr, state.ns, row, 0, {
    virt_lines = { virt_text },
    virt_lines_above = true,
    virt_lines_overflow = "scroll",
    hl_mode = "combine",
  })
  -- Make sure the lens above the first line is visible (neovim/neovim#16166).
  if row == 0 and api.nvim_get_current_buf() == bufnr and vim.fn.winsaveview().topline == 1 then
    vim.fn.winrestview({ topfill = 1 })
  end
end

---@param bufnr integer
---@param client_id integer
---@param state rc.lsp.codelens.State
---@param toprow integer
---@param botrow integer
local function render_visible_range(bufnr, client_id, state, toprow, botrow)
  if state.tick ~= vim.b[bufnr].changedtick then
    return
  end
  botrow = math.min(botrow, api.nvim_buf_line_count(bufnr) - 1)
  for row = math.max(toprow, 0), botrow do
    render_row(bufnr, client_id, state, row)
  end
end

---@param bufnr integer
---@param client_id integer
---@param state rc.lsp.codelens.State
local function render_windows(bufnr, client_id, state)
  for _, win in ipairs(api.nvim_list_wins()) do
    if api.nvim_win_get_buf(win) == bufnr then
      local top = vim.fn.line("w0", win) - 1
      local bot = vim.fn.line("w$", win) - 1
      render_visible_range(bufnr, client_id, state, top, bot)
    end
  end
end

---@param bufnr integer
---@param client_id integer
---@param state rc.lsp.codelens.State
---@param lenses lsp.CodeLens[]
local function apply_lenses(bufnr, client_id, state, lenses)
  local line_count = api.nvim_buf_line_count(bufnr)
  local row_lenses = {} ---@type table<integer, rc.lsp.codelens.RowLenses>
  for _, lens in ipairs(lenses) do
    local row = lens.range.start.line
    if row >= 0 and row < line_count then
      row_lenses[row] = row_lenses[row] or { lenses = {}, resolving = {} }
      table.insert(row_lenses[row].lenses, lens)
    end
  end
  for _, rl in pairs(row_lenses) do
    table.sort(rl.lenses, function(a, b)
      return a.range.start.character < b.range.start.character
    end)
  end
  state.row_lenses = row_lenses
  -- Drop extmarks on rows that lost their lenses; keep the rest until re-rendered.
  for _, mark in ipairs(api.nvim_buf_get_extmarks(bufnr, state.ns, 0, -1, {})) do
    if not row_lenses[mark[2]] then
      api.nvim_buf_del_extmark(bufnr, state.ns, mark[1])
    end
  end
  render_windows(bufnr, client_id, state)
end

--- Request CodeLens for `bufnr` (all tracked clients when `client_id` is nil).
---@param bufnr integer
---@param client_id? integer
function M.refresh(bufnr, client_id)
  local clients = buf_state[bufnr]
  if not clients then
    return
  end
  if client_id == nil then
    for id in pairs(clients) do
      M.refresh(bufnr, id)
    end
    return
  end
  local state = clients[client_id]
  local client = vim.lsp.get_client_by_id(client_id)
  if not state then
    return
  elseif not client or not api.nvim_buf_is_loaded(bufnr) then
    M.clear(bufnr, client_id)
    return
  end

  cancel(state, client_id)
  state.seq = state.seq + 1
  local req_seq = state.seq
  local tick = vim.b[bufnr].changedtick
  local req_id ---@type integer?
  local params = { textDocument = vim.lsp.util.make_text_document_params(bufnr) }
  local ok
  ok, req_id = client:request("textDocument/codeLens", params, function(err, result)
    if req_id then
      state.pending_reqs[req_id] = nil
    end
    if err then
      if not is_ignorable(err) then
        vim.lsp.log.warn("rc.lsp.codelens: textDocument/codeLens", err)
      end
      return
    end
    if
      not api.nvim_buf_is_loaded(bufnr)
      or buf_state[bufnr] == nil
      or buf_state[bufnr][client_id] ~= state
      or state.seq ~= req_seq
      or vim.b[bufnr].changedtick ~= tick
    then
      return
    end
    state.tick = tick
    apply_lenses(bufnr, client_id, state, result or {})
  end, bufnr)
  if ok and req_id then
    state.pending_reqs[req_id] = true
  end
end

---@param bufnr integer
---@param client_id integer
local function refresh_debounced(bufnr, client_id)
  local state = buf_state[bufnr] and buf_state[bufnr][client_id]
  if not state then
    return
  end
  state.timer = state.timer or assert(uv.new_timer())
  state.timer:stop()
  state.timer:start(
    DEBOUNCE_MS,
    0,
    vim.schedule_wrap(function()
      if buf_state[bufnr] and buf_state[bufnr][client_id] == state then
        M.refresh(bufnr, client_id)
      end
    end)
  )
end

--- Refresh all tracked buffers for `client_id`.
---@param client_id integer
function M.refresh_client(client_id)
  for bufnr, clients in pairs(buf_state) do
    if clients[client_id] then
      M.refresh(bufnr, client_id)
    end
  end
end

--- Stop tracking and remove CodeLens of `client_id` (all clients when nil) from `bufnr`.
---@param bufnr integer
---@param client_id? integer
function M.clear(bufnr, client_id)
  local clients = buf_state[bufnr]
  if not clients then
    return
  end
  for id, state in pairs(clients) do
    if client_id == nil or id == client_id then
      cancel(state, id)
      if api.nvim_buf_is_valid(bufnr) then
        api.nvim_buf_clear_namespace(bufnr, state.ns, 0, -1)
      end
      clients[id] = nil
    end
  end
  if next(clients) == nil then
    buf_state[bufnr] = nil
  end
end

function M.setup()
  if initialized then
    return
  end
  initialized = true

  api.nvim_set_decoration_provider(api.nvim_create_namespace("rc.lsp.codelens.provider"), {
    on_win = function(_, _, bufnr, toprow, botrow)
      local clients = buf_state[bufnr]
      if clients then
        for client_id, state in pairs(clients) do
          render_visible_range(bufnr, client_id, state, toprow, botrow)
        end
      end
      return false
    end,
  })

  vim.lsp.handlers["workspace/codeLens/refresh"] = function(_, _, ctx)
    M.refresh_client(ctx.client_id)
    return vim.NIL
  end

  local group = api.nvim_create_augroup("rc.lsp.codelens", { clear = true })
  api.nvim_create_autocmd({ "TextChanged", "InsertLeave", "BufWritePost" }, {
    group = group,
    callback = function(ev)
      for client_id in pairs(buf_state[ev.buf] or {}) do
        refresh_debounced(ev.buf, client_id)
      end
    end,
  })
  api.nvim_create_autocmd("LspDetach", {
    group = group,
    callback = function(ev)
      M.clear(ev.buf, ev.data.client_id)
    end,
  })
  api.nvim_create_autocmd({ "BufWipeout", "BufUnload" }, {
    group = group,
    callback = function(ev)
      M.clear(ev.buf)
    end,
  })
end

---@param client vim.lsp.Client
---@param bufnr integer
function M.attach(client, bufnr)
  M.setup()
  buf_state[bufnr] = buf_state[bufnr] or {}
  if not buf_state[bufnr][client.id] then
    buf_state[bufnr][client.id] = { ns = get_ns(client.id), row_lenses = {}, seq = 0, pending_reqs = {} }
  end
  M.refresh(bufnr, client.id)
end

return M
