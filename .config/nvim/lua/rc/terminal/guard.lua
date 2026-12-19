--- Confirm before quitting or restarting Neovim when a terminal is running a command.
---
--- Busy detection uses three layers so both interactive shells and direct command
--- terminals work across Windows (pwsh/cmd) and Unix (zsh/bash):
---   1. OSC 133 shell integration (`TermRequest`) emitted by pwsh (`win/profile.ps1`)
---      and zsh (`bin/_nvim_hooks.zsh`), handling shell builtins and avoiding false
---      positives from background prompt workers (e.g. zsh-async / pure).
---   2. Direct command terminals (e.g. `:term cargo test`, overseer, oil actions)
---      are considered busy as long as their job is alive.
---   3. Fallback child-process inspection for interactive shells without OSC 133
---      (Windows: LuaJIT FFI Toolhelp snapshot, Linux: `/proc`, macOS: `pgrep`).
local M = {}

local INTERACTIVE_SHELLS = {
  ash = true,
  bash = true,
  cmd = true,
  csh = true,
  dash = true,
  fish = true,
  ksh = true,
  nu = true,
  nushell = true,
  powershell = true,
  pwsh = true,
  sh = true,
  tcsh = true,
  zsh = true,
}

local NON_INTERACTIVE_FLAGS = {
  ["-c"] = true,
  ["-command"] = true,
  ["-encodedcommand"] = true,
  ["-enc"] = true,
  ["-file"] = true,
  ["-f"] = true,
  ["/c"] = true,
  ["/k"] = true,
}

local QUIT_ALL_CMDS = {
  qall = true,
  wqall = true,
  xall = true,
}

local QUIT_WIN_CMDS = {
  quit = true,
  wq = true,
  xit = true,
}

local win_ffi_ready = nil ---@type boolean?

--- Lazily declare Win32 Toolhelp FFI bindings for child-process lookup.
---@return boolean
local function ensure_win_ffi()
  if win_ffi_ready ~= nil then
    return win_ffi_ready
  end
  local ok_ffi, ffi = pcall(require, "ffi")
  if not ok_ffi then
    win_ffi_ready = false
    return false
  end
  local ok_cdef = pcall(
    ffi.cdef,
    [[
      typedef void* HANDLE;
      typedef unsigned long DWORD;
      typedef long LONG;
      typedef struct {
        DWORD dwSize;
        DWORD cntUsage;
        DWORD th32ProcessID;
        uintptr_t th32DefaultHeapID;
        DWORD th32ModuleID;
        DWORD cntThreads;
        DWORD th32ParentProcessID;
        LONG pcPriClassBase;
        DWORD dwFlags;
        char szExeFile[260];
      } RC_TERM_PROCESSENTRY32A;
      HANDLE CreateToolhelp32Snapshot(DWORD dwFlags, DWORD th32ProcessID);
      int Process32First(HANDLE hSnapshot, RC_TERM_PROCESSENTRY32A* lppe);
      int Process32Next(HANDLE hSnapshot, RC_TERM_PROCESSENTRY32A* lppe);
      int CloseHandle(HANDLE hObject);
    ]]
  )
  win_ffi_ready = ok_cdef
  return ok_cdef
end

--- Find direct child processes of `pid` on Windows via Toolhelp32 snapshot.
---@param pid integer
---@return { pid: integer, name: string }[]
local function get_win_child_processes(pid)
  if not ensure_win_ffi() then
    return {}
  end
  local ffi = require("ffi")
  local TH32CS_SNAPPROCESS = 0x00000002
  local INVALID_HANDLE_VALUE = ffi.cast("HANDLE", -1)
  local snap = ffi.C.CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0)
  if snap == INVALID_HANDLE_VALUE then
    return {}
  end

  local entry = ffi.new("RC_TERM_PROCESSENTRY32A")
  entry.dwSize = ffi.sizeof("RC_TERM_PROCESSENTRY32A")
  local children = {}
  if ffi.C.Process32First(snap, entry) ~= 0 then
    repeat
      if tonumber(entry.th32ParentProcessID) == pid then
        local name = ffi.string(entry.szExeFile)
        local lower = name:lower()
        if lower ~= "conhost.exe" and lower ~= "openconsole.exe" then
          table.insert(children, {
            pid = tonumber(entry.th32ProcessID) --[[@as integer]],
            name = name:gsub("%.[eE][xX][eE]$", ""),
          })
        end
      end
    until ffi.C.Process32Next(snap, entry) == 0
  end
  ffi.C.CloseHandle(snap)
  return children
end

--- Find direct child processes of `pid` on Linux via `/proc` (no subprocess).
---@param pid integer
---@return { pid: integer, name: string }[]
local function get_linux_child_processes(pid)
  local children = {}
  local tasks = vim.fn.glob(string.format("/proc/%d/task/*/children", pid), false, true)
  for _, path in ipairs(tasks) do
    local ok, lines = pcall(vim.fn.readfile, path)
    if ok and lines then
      for _, line in ipairs(lines) do
        for child_pid_str in line:gmatch("%d+") do
          local child_pid = tonumber(child_pid_str)
          if child_pid then
            local ok_comm, comm = pcall(vim.fn.readfile, string.format("/proc/%d/comm", child_pid))
            local name = (ok_comm and comm and comm[1] and comm[1] ~= "") and comm[1] or child_pid_str
            table.insert(children, { pid = child_pid, name = name })
          end
        end
      end
    end
  end
  return children
end

--- Find direct child processes of `pid` on Unix/macOS/Windows.
---@param pid integer
---@return { pid: integer, name: string }[]
local function get_child_processes(pid)
  if vim.fn.has("win32") == 1 then
    return get_win_child_processes(pid)
  end
  if vim.fn.isdirectory("/proc/" .. tostring(pid)) == 1 then
    return get_linux_child_processes(pid)
  end
  if vim.fn.executable("pgrep") == 1 then
    local res = vim.system({ "pgrep", "-P", tostring(pid) }, { text = true }):wait(200)
    if res.code == 0 and res.stdout then
      local children = {}
      for child_pid_str in res.stdout:gmatch("%d+") do
        local child_pid = tonumber(child_pid_str)
        if child_pid then
          local ps = vim.system({ "ps", "-p", child_pid_str, "-o", "comm=" }, { text = true }):wait(200)
          local name = ps.code == 0 and ps.stdout and vim.trim(ps.stdout) or ""
          table.insert(children, { pid = child_pid, name = name ~= "" and name or child_pid_str })
        end
      end
      return children
    end
  end
  return {}
end

--- Normalize an executable path/token to a lowercase basename without `.exe`.
---@param token string
---@return string
local function normalize_prog(token)
  local prog = token:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
  prog = prog:match("([^/\\]+)$") or prog
  return prog:lower():gsub("%.exe$", "")
end

--- Check whether `argv` is Neovim's shell wrapper (e.g. `cmd.exe /s /c ...` or `sh -c ...`).
---@param argv string[]?
---@return boolean
local function is_shell_wrapper_argv(argv)
  if not argv or #argv < 3 then
    return false
  end
  local prog = normalize_prog(argv[1])
  if not INTERACTIVE_SHELLS[prog] then
    return false
  end
  for i = 2, #argv - 1 do
    local flag = argv[i]:lower()
    if flag == "-c" or flag == "/c" then
      return true
    end
  end
  return false
end

--- Find an active child process name for an interactive shell PID.
--- Unwraps one level if `pid` is Neovim's outer shell wrapper (e.g. `cmd.exe /s /c pwsh`).
---@param pid integer
---@param wrapped boolean
---@return string?
local function find_child_process(pid, wrapped)
  local children = get_child_processes(pid)
  if #children == 0 then
    return nil
  end
  if wrapped and #children == 1 and INTERACTIVE_SHELLS[normalize_prog(children[1].name)] then
    local inner = get_child_processes(children[1].pid)
    return inner[1] and inner[1].name or nil
  end
  return children[1].name
end

--- Extract the launched command string from a `term://{cwd}//{pid}:{cmd}` buffer name,
--- stripping toggleterm's trailing metadata suffix (`;#toggleterm#N` or `&::toggleterm::N`).
---@param buf integer
---@return string
local function get_terminal_buf_command(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local cmd = name:match("^term://.-//%d+:(.*)$") or ""
  cmd = cmd:gsub("[;&]%s*#toggleterm#%d+%s*$", "")
  cmd = cmd:gsub("&::toggleterm::%d+%s*$", "")
  return vim.trim(cmd)
end

--- Resolve command tokens and display string for a terminal buffer/channel.
--- Handles both string-launched (`termopen("cmd")` wrapped by `vim.o.shell`) and
--- list-launched (`jobstart({"prog", ...}, { term = true })`) terminals.
---@param buf integer
---@param chan integer
---@return string[] tokens
---@return string display
---@return boolean wrapped
local function get_terminal_command(buf, chan)
  local buf_cmd = get_terminal_buf_command(buf)
  local ok, info = pcall(vim.api.nvim_get_chan_info, chan)
  local argv = ok and info and info.argv or nil

  if argv and #argv > 0 and not is_shell_wrapper_argv(argv) then
    return argv, table.concat(argv, " "), false
  end

  local tokens = {}
  for token in buf_cmd:gmatch("%S+") do
    table.insert(tokens, token)
  end
  return tokens, buf_cmd, argv ~= nil and is_shell_wrapper_argv(argv)
end

--- Check whether command tokens launch an interactive shell.
---@param tokens string[]
---@return boolean
local function is_interactive_shell_cmd(tokens)
  if #tokens == 0 then
    return true
  end

  local prog = normalize_prog(tokens[1])
  if not INTERACTIVE_SHELLS[prog] then
    return false
  end

  for i = 2, #tokens do
    local flag = tokens[i]:lower()
    if NON_INTERACTIVE_FLAGS[flag] then
      return false
    end
  end
  return true
end

---@class rc.terminal.RunningInfo
---@field buf integer
---@field label string

--- Build a short human-readable label for a running terminal.
---@param buf integer
---@param cmd string?
---@return string
local function format_label(buf, cmd)
  local toggle_num = vim.b[buf].toggle_number
  local detail = cmd and vim.trim(cmd) or ""
  if #detail > 40 then
    detail = detail:sub(1, 37) .. "..."
  end
  if toggle_num then
    if detail ~= "" then
      return string.format("Term #%d: %s", toggle_num, detail)
    end
    return string.format("Term #%d", toggle_num)
  end
  if detail ~= "" then
    return detail
  end
  return string.format("Term buf %d", buf)
end

--- Inspect a single terminal buffer and return RunningInfo if it is executing a command.
---@param buf integer
---@return rc.terminal.RunningInfo?
local function check_terminal_running(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "terminal" then
    return nil
  end

  local chan = vim.bo[buf].channel
  if not chan or chan <= 0 then
    return nil
  end
  if vim.fn.jobwait({ chan }, 0)[1] ~= -1 then
    return nil
  end

  -- Layer 1: OSC 133 shell integration (authoritative when present)
  if vim.b[buf].rc_term_has_osc133 then
    if vim.b[buf].rc_term_busy then
      return {
        buf = buf,
        label = format_label(buf, vim.b[buf].rc_term_cmd),
      }
    end
    return nil
  end

  -- Layer 2: Non-interactive / direct command terminal (alive job == running)
  local tokens, display, wrapped = get_terminal_command(buf, chan)
  if not is_interactive_shell_cmd(tokens) then
    return {
      buf = buf,
      label = format_label(buf, display),
    }
  end

  -- Layer 3: Fallback for interactive shells without OSC 133
  local ok_pid, pid = pcall(vim.fn.jobpid, chan)
  if ok_pid and type(pid) == "number" and pid > 0 then
    local child = find_child_process(pid, wrapped)
    if child then
      return {
        buf = buf,
        label = format_label(buf, child),
      }
    end
  end

  return nil
end

--- Return all terminal buffers currently running a command.
---@return rc.terminal.RunningInfo[]
function M.get_running()
  local running = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local info = check_terminal_running(buf)
    if info then
      table.insert(running, info)
    end
  end
  return running
end

--- Focus a terminal buffer, opening it if hidden.
--- Returns a cleanup function that closes any temporary window created for preview.
---@param buf integer
---@return fun()
local function focus_terminal(buf)
  local wins = vim.fn.win_findbuf(buf)
  if #wins > 0 then
    -- Prefer a window in the current tabpage
    local cur_tab = vim.api.nvim_get_current_tabpage()
    local target = wins[1]
    for _, win in ipairs(wins) do
      if vim.api.nvim_win_get_tabpage(win) == cur_tab then
        target = win
        break
      end
    end
    vim.api.nvim_set_current_win(target)
    return function() end
  end

  -- Try toggleterm if loaded and owning this buffer
  local tt = package.loaded["toggleterm.terminal"]
  if tt then
    local term = tt.find(function(t)
      return t.bufnr == buf
    end)
    if term then
      term:open()
      vim.cmd.stopinsert()
      return function()
        if term:is_open() then
          term:close()
        end
      end
    end
  end

  -- Generic hidden terminal buffer: open in a bottom split
  vim.cmd("botright split")
  local tmp_win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(tmp_win, buf)
  return function()
    if vim.api.nvim_win_is_valid(tmp_win) and #vim.api.nvim_list_wins() > 1 then
      pcall(vim.api.nvim_win_close, tmp_win, true)
    end
  end
end

--- Check whether closing the current window with `:q`/`:wq`/`:x` will exit Neovim.
---@return boolean
local function will_quit_nvim()
  if #vim.api.nvim_list_tabpages() > 1 then
    return false
  end
  local cur_win = vim.api.nvim_get_current_win()
  if vim.api.nvim_win_get_config(cur_win).relative ~= "" then
    return false
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if win ~= cur_win and vim.api.nvim_win_get_config(win).relative == "" then
      return false
    end
  end
  return true
end

--- Check whether `:restart`'s `+{cmd}` argument forces exit (e.g. `:restart +qall!`).
---@param args string[]?
---@return boolean
local function restart_forces_quit(args)
  if not args then
    return false
  end
  for _, arg in ipairs(args) do
    local plus_cmd = arg:match("^%+(.*)$")
    if plus_cmd then
      local ok, parsed = pcall(vim.api.nvim_parse_cmd, plus_cmd, {})
      if ok and parsed then
        if parsed.cmd == "cquit" then
          return true
        end
        if (QUIT_ALL_CMDS[parsed.cmd] or QUIT_WIN_CMDS[parsed.cmd]) and parsed.bang then
          return true
        end
      end
      break
    end
  end
  return false
end

--- Classify a command line and return `"restart"`, `"quit"`, or `nil` if it does not
--- need a running-terminal confirmation.
---@param cmdline string
---@return "restart" | "quit" | nil
function M.classify_cmdline(cmdline)
  local current = vim.trim(cmdline)
  local guard_action = nil ---@type "restart" | "quit" | nil
  local safety = 0

  while current ~= "" and safety < 16 do
    safety = safety + 1
    local ok, parsed = pcall(vim.api.nvim_parse_cmd, current, {})
    if not ok or not parsed then
      return guard_action
    end

    local cmd = parsed.cmd
    if cmd == "restart" then
      if not restart_forces_quit(parsed.args) then
        guard_action = "restart"
      end
    elseif QUIT_ALL_CMDS[cmd] then
      if not parsed.bang then
        guard_action = guard_action or "quit"
      end
    elseif QUIT_WIN_CMDS[cmd] then
      if not parsed.bang and will_quit_nvim() then
        guard_action = guard_action or "quit"
      end
    end

    current = vim.trim(parsed.nextcmd or "")
  end

  return guard_action
end

--- Execute a saved Ex command line, reporting genuine errors cleanly without a Lua stack trace.
---@param cmdline string
local function exec_cmdline(cmdline)
  local ok, err = pcall(vim.api.nvim_exec2, cmdline, {})
  if not ok and type(err) == "string" then
    local msg = err:match("Vim%(.-%):(.*)") or err
    msg = vim.trim(msg)
    if msg ~= "" then
      vim.api.nvim_echo({ { msg, "ErrorMsg" } }, true, {})
    end
  end
end

--- Focus running terminal(s), ask for confirmation, and run `cmdline` if approved.
---@param cmdline string
---@param action "restart" | "quit"
local function confirm_and_execute(cmdline, action)
  local running = M.get_running()
  if #running == 0 then
    exec_cmdline(cmdline)
    return
  end

  local orig_win = vim.api.nvim_get_current_win()
  local verb = action == "restart" and "Restart" or "Quit"
  local total = #running
  local proceed = true

  for i, info in ipairs(running) do
    local restore_tmp = focus_terminal(info.buf)
    vim.cmd.redraw()

    local msg
    local choices
    if total > 1 then
      msg = string.format("Terminal [%d/%d] is running (%s). %s anyway?", i, total, info.label, verb)
      choices = "&Yes\n&No\n&All"
    else
      msg = string.format("Terminal is running (%s). %s anyway?", info.label, verb)
      choices = "&Yes\n&No"
    end

    local choice = vim.fn.confirm(msg, choices, 2, "Question")
    if choice == 3 and total > 1 then
      -- Approve all remaining terminals
      restore_tmp()
      break
    elseif choice == 1 then
      -- Approved this terminal; clean up temporary window before moving to the next
      restore_tmp()
    else
      -- Cancelled: stay focused on this running terminal
      proceed = false
      break
    end
  end

  if not proceed then
    return
  end

  if vim.api.nvim_win_is_valid(orig_win) then
    pcall(vim.api.nvim_set_current_win, orig_win)
  end
  exec_cmdline(cmdline)
end

---@param ev vim.api.keyset.create_autocmd.callback_args
local function on_term_request(ev)
  local seq = ev.data and ev.data.sequence
  if type(seq) ~= "string" then
    return
  end

  -- Track command name from WezTerm UserVar (emitted by win/profile.ps1)
  local b64_prog = seq:match("^\027%]1337;SetUserVar=WEZTERM_PROG=(.*)$")
  if b64_prog then
    local ok, decoded = pcall(vim.base64.decode, b64_prog)
    if ok then
      vim.b[ev.buf].rc_term_prog = vim.trim(decoded)
    end
    return
  end

  -- Track OSC 133 shell integration markers
  local marker, rest = seq:match("^\027%]133;([ABCD])(.*)$")
  if not marker then
    return
  end

  vim.b[ev.buf].rc_term_has_osc133 = true
  if marker == "C" then
    vim.b[ev.buf].rc_term_busy = true
    local explicit_cmd = rest:match(";cmd=([^;]*)")
    if explicit_cmd and explicit_cmd ~= "" then
      vim.b[ev.buf].rc_term_cmd = explicit_cmd
    elseif vim.b[ev.buf].rc_term_prog and vim.b[ev.buf].rc_term_prog ~= "" then
      vim.b[ev.buf].rc_term_cmd = vim.b[ev.buf].rc_term_prog
    end
  else
    vim.b[ev.buf].rc_term_busy = false
    vim.b[ev.buf].rc_term_cmd = nil
  end
end

function M.setup()
  if vim.g.vscode then
    return
  end

  local group = vim.api.nvim_create_augroup("rc.terminal.guard", { clear = true })

  vim.api.nvim_create_autocmd("TermRequest", {
    group = group,
    desc = "Track terminal command execution state via OSC 133",
    callback = on_term_request,
  })

  vim.api.nvim_create_autocmd("TermClose", {
    group = group,
    desc = "Clear terminal running state on process exit",
    callback = function(ev)
      if vim.api.nvim_buf_is_valid(ev.buf) then
        vim.b[ev.buf].rc_term_busy = false
        vim.b[ev.buf].rc_term_cmd = nil
      end
    end,
  })

  local guarding = false
  vim.api.nvim_create_autocmd("CmdlineLeave", {
    group = group,
    pattern = ":",
    desc = "Confirm before :q/:restart when a terminal is running a command",
    callback = function()
      if guarding or vim.v.event.abort then
        return
      end

      local cmdline = vim.fn.getcmdline()
      local action = M.classify_cmdline(cmdline)
      if not action then
        return
      end

      if #M.get_running() == 0 then
        return
      end

      -- Keep the command in history and defer execution until after confirmation
      vim.fn.histadd(":", cmdline)
      vim.fn.setcmdline("")

      guarding = true
      vim.schedule(function()
        local ok, err = pcall(confirm_and_execute, cmdline, action)
        guarding = false
        if not ok then
          vim.notify(tostring(err), vim.log.levels.ERROR)
        end
      end)
    end,
  })
end

return M
