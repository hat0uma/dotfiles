#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#define WIN32_LEAN_AND_MEAN

#include <windows.h>
#include <shellapi.h>
#include <tlhelp32.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <wchar.h>

typedef struct {
    wchar_t *data;
    size_t len;
    size_t cap;
} StrBuf;

static void sb_init(StrBuf *sb) {
    sb->cap = 256;
    sb->len = 0;
    sb->data = (wchar_t *)malloc(sb->cap * sizeof(wchar_t));
    if (sb->data) {
        sb->data[0] = L'\0';
    }
}

static void sb_free(StrBuf *sb) {
    free(sb->data);
    sb->data = NULL;
    sb->len = 0;
    sb->cap = 0;
}

static bool sb_reserve(StrBuf *sb, size_t extra) {
    if (!sb->data) {
        return false;
    }
    size_t needed = sb->len + extra + 1;
    if (needed <= sb->cap) {
        return true;
    }
    size_t new_cap = sb->cap;
    while (new_cap < needed) {
        new_cap *= 2;
    }
    wchar_t *next = (wchar_t *)realloc(sb->data, new_cap * sizeof(wchar_t));
    if (!next) {
        return false;
    }
    sb->data = next;
    sb->cap = new_cap;
    return true;
}

static bool sb_append_char(StrBuf *sb, wchar_t c) {
    if (!sb_reserve(sb, 1)) {
        return false;
    }
    sb->data[sb->len++] = c;
    sb->data[sb->len] = L'\0';
    return true;
}

// Quote an argument following Windows CommandLineToArgvW / MSVCRT rules.
static bool sb_append_quoted_arg(StrBuf *sb, const wchar_t *arg) {
    if (sb->len > 0 && !sb_append_char(sb, L' ')) {
        return false;
    }
    if (!sb_append_char(sb, L'"')) {
        return false;
    }
    size_t backslashes = 0;
    for (const wchar_t *p = arg; *p; ++p) {
        if (*p == L'\\') {
            backslashes++;
        } else if (*p == L'"') {
            for (size_t i = 0; i < backslashes * 2 + 1; ++i) {
                if (!sb_append_char(sb, L'\\')) {
                    return false;
                }
            }
            backslashes = 0;
            if (!sb_append_char(sb, L'"')) {
                return false;
            }
        } else {
            for (size_t i = 0; i < backslashes; ++i) {
                if (!sb_append_char(sb, L'\\')) {
                    return false;
                }
            }
            backslashes = 0;
            if (!sb_append_char(sb, *p)) {
                return false;
            }
        }
    }
    for (size_t i = 0; i < backslashes * 2; ++i) {
        if (!sb_append_char(sb, L'\\')) {
            return false;
        }
    }
    return sb_append_char(sb, L'"');
}

typedef struct {
    DWORD pid;
    DWORD ppid;
    wchar_t exe[MAX_PATH];
} ProcInfo;

typedef struct {
    ProcInfo *items;
    size_t count;
    size_t cap;
} ProcList;

static void proc_list_free(ProcList *list) {
    free(list->items);
    list->items = NULL;
    list->count = 0;
    list->cap = 0;
}

static bool proc_list_snapshot(ProcList *list) {
    list->items = NULL;
    list->count = 0;
    list->cap = 0;

    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) {
        return false;
    }

    PROCESSENTRY32W pe;
    pe.dwSize = sizeof(pe);
    if (Process32FirstW(snap, &pe)) {
        do {
            if (list->count == list->cap) {
                size_t new_cap = list->cap ? list->cap * 2 : 128;
                ProcInfo *next = (ProcInfo *)realloc(list->items, new_cap * sizeof(ProcInfo));
                if (!next) {
                    CloseHandle(snap);
                    proc_list_free(list);
                    return false;
                }
                list->items = next;
                list->cap = new_cap;
            }
            ProcInfo *item = &list->items[list->count++];
            item->pid = pe.th32ProcessID;
            item->ppid = pe.th32ParentProcessID;
            wcsncpy(item->exe, pe.szExeFile, MAX_PATH - 1);
            item->exe[MAX_PATH - 1] = L'\0';
        } while (Process32NextW(snap, &pe));
    }

    CloseHandle(snap);
    return true;
}

static const ProcInfo *proc_list_find(const ProcList *list, DWORD pid) {
    for (size_t i = 0; i < list->count; ++i) {
        if (list->items[i].pid == pid) {
            return &list->items[i];
        }
    }
    return NULL;
}

typedef struct {
    wchar_t pipe_path[MAX_PATH];
    DWORD nvim_pid;
    DWORD neovide_pid;
    HWND hwnd;
    uint32_t zorder;
} Candidate;

static bool parse_nvim_pipe_pid(const wchar_t *name, DWORD *out_pid) {
    // Matches "nvim.<pid>.<n>" (e.g., "nvim.17868.0")
    if (wcsncmp(name, L"nvim.", 5) != 0) {
        return false;
    }
    const wchar_t *p = name + 5;
    if (*p < L'0' || *p > L'9') {
        return false;
    }
    unsigned long pid = 0;
    while (*p >= L'0' && *p <= L'9') {
        pid = pid * 10 + (unsigned long)(*p - L'0');
        p++;
    }
    if (*p != L'.' || pid == 0) {
        return false;
    }
    p++;
    if (*p < L'0' || *p > L'9') {
        return false;
    }
    while (*p >= L'0' && *p <= L'9') {
        p++;
    }
    if (*p != L'\0') {
        return false;
    }
    *out_pid = (DWORD)pid;
    return true;
}

static bool pid_in_array(const DWORD *pids, size_t count, DWORD pid) {
    for (size_t i = 0; i < count; ++i) {
        if (pids[i] == pid) {
            return true;
        }
    }
    return false;
}

// Walk up from nvim_pid to find a hosting neovide.exe process.
// Only allows Scoop/wrapper nvim.exe shims in between so nested nvim processes
// (e.g. inside :terminal or spawned --headless children) are ignored.
static DWORD find_hosting_neovide_pid(
    const ProcList *procs,
    DWORD nvim_pid,
    const DWORD *all_pipe_pids,
    size_t all_pipe_count
) {
    const ProcInfo *cur = proc_list_find(procs, nvim_pid);
    if (!cur) {
        return 0;
    }
    DWORD pid = cur->ppid;
    for (int depth = 0; depth < 8 && pid != 0; ++depth) {
        const ProcInfo *parent = proc_list_find(procs, pid);
        if (!parent) {
            return 0;
        }
        if (_wcsicmp(parent->exe, L"neovide.exe") == 0) {
            return parent->pid;
        }
        if (_wcsicmp(parent->exe, L"nvim.exe") == 0) {
            // If an ancestor nvim.exe already owns a server pipe, this process
            // is a child nvim (e.g. headless helper), not Neovide's primary nvim.
            if (pid_in_array(all_pipe_pids, all_pipe_count, parent->pid)) {
                return 0;
            }
            pid = parent->ppid;
            continue;
        }
        return 0;
    }
    return 0;
}

typedef struct {
    Candidate *candidates;
    size_t count;
    uint32_t next_zorder;
} EnumCtx;

static BOOL CALLBACK enum_windows_cb(HWND hwnd, LPARAM lparam) {
    EnumCtx *ctx = (EnumCtx *)lparam;
    if (!IsWindowVisible(hwnd) || GetWindow(hwnd, GW_OWNER) != NULL) {
        return TRUE;
    }
    DWORD pid = 0;
    GetWindowThreadProcessId(hwnd, &pid);
    if (pid == 0) {
        return TRUE;
    }

    uint32_t z = ctx->next_zorder++;
    for (size_t i = 0; i < ctx->count; ++i) {
        if (ctx->candidates[i].neovide_pid == pid && ctx->candidates[i].hwnd == NULL) {
            ctx->candidates[i].hwnd = hwnd;
            ctx->candidates[i].zorder = z;
        }
    }
    return TRUE;
}

static bool read_last_server_pipe(wchar_t *out, size_t out_cap) {
    // Match Neovim's Windows stdpath("state"): ($XDG_STATE_HOME or $LOCALAPPDATA)\<NVIM_APPNAME or nvim>-data
    wchar_t base_dir[MAX_PATH];
    DWORD n = GetEnvironmentVariableW(L"XDG_STATE_HOME", base_dir, MAX_PATH);
    if (n == 0 || n >= MAX_PATH) {
        n = GetEnvironmentVariableW(L"LOCALAPPDATA", base_dir, MAX_PATH);
        if (n == 0 || n >= MAX_PATH) {
            return false;
        }
    }

    wchar_t app_name[MAX_PATH];
    DWORD an = GetEnvironmentVariableW(L"NVIM_APPNAME", app_name, MAX_PATH);
    if (an == 0 || an >= MAX_PATH) {
        wcscpy(app_name, L"nvim");
    }

    wchar_t state_path[MAX_PATH];
    if (swprintf(state_path, MAX_PATH, L"%ls\\%ls-data\\neovide-last-server", base_dir, app_name) < 0) {
        return false;
    }

    HANDLE h = CreateFileW(state_path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) {
        return false;
    }

    char buf[512];
    DWORD read = 0;
    BOOL ok = ReadFile(h, buf, sizeof(buf) - 1, &read, NULL);
    CloseHandle(h);
    if (!ok || read == 0) {
        return false;
    }
    buf[read] = '\0';

    while (read > 0 && (buf[read - 1] == '\r' || buf[read - 1] == '\n' || buf[read - 1] == ' ' || buf[read - 1] == '\t')) {
        buf[--read] = '\0';
    }
    if (read == 0) {
        return false;
    }

    int wlen = MultiByteToWideChar(CP_UTF8, 0, buf, -1, out, (int)out_cap);
    return wlen > 1;
}

static bool find_neovide_target(Candidate *out_target) {
    ProcList procs;
    if (!proc_list_snapshot(&procs)) {
        return false;
    }

    WIN32_FIND_DATAW fd;
    HANDLE find = FindFirstFileW(L"\\\\.\\pipe\\nvim.*", &fd);
    if (find == INVALID_HANDLE_VALUE) {
        proc_list_free(&procs);
        return false;
    }

    typedef struct {
        wchar_t name[MAX_PATH];
        DWORD pid;
    } RawPipe;

    RawPipe *raw_pipes = NULL;
    DWORD *all_pids = NULL;
    size_t raw_count = 0;
    size_t raw_cap = 0;

    do {
        DWORD pid = 0;
        if (!parse_nvim_pipe_pid(fd.cFileName, &pid)) {
            continue;
        }
        if (raw_count == raw_cap) {
            size_t new_cap = raw_cap ? raw_cap * 2 : 16;
            RawPipe *next_pipes = (RawPipe *)realloc(raw_pipes, new_cap * sizeof(RawPipe));
            DWORD *next_pids = (DWORD *)realloc(all_pids, new_cap * sizeof(DWORD));
            if (!next_pipes || !next_pids) {
                free(next_pipes ? next_pipes : raw_pipes);
                free(next_pids ? next_pids : all_pids);
                FindClose(find);
                proc_list_free(&procs);
                return false;
            }
            raw_pipes = next_pipes;
            all_pids = next_pids;
            raw_cap = new_cap;
        }
        wcsncpy(raw_pipes[raw_count].name, fd.cFileName, MAX_PATH - 1);
        raw_pipes[raw_count].name[MAX_PATH - 1] = L'\0';
        raw_pipes[raw_count].pid = pid;
        all_pids[raw_count] = pid;
        raw_count++;
    } while (FindNextFileW(find, &fd));
    FindClose(find);

    Candidate *candidates = NULL;
    size_t cand_count = 0;
    if (raw_count > 0) {
        candidates = (Candidate *)calloc(raw_count, sizeof(Candidate));
    }

    for (size_t i = 0; i < raw_count && candidates; ++i) {
        DWORD neovide_pid = find_hosting_neovide_pid(&procs, raw_pipes[i].pid, all_pids, raw_count);
        if (neovide_pid == 0) {
            continue;
        }
        Candidate *c = &candidates[cand_count++];
        swprintf(c->pipe_path, MAX_PATH, L"\\\\.\\pipe\\%ls", raw_pipes[i].name);
        c->nvim_pid = raw_pipes[i].pid;
        c->neovide_pid = neovide_pid;
        c->hwnd = NULL;
        c->zorder = UINT32_MAX;
    }

    free(raw_pipes);
    free(all_pids);
    proc_list_free(&procs);

    if (cand_count == 0) {
        free(candidates);
        return false;
    }

    EnumCtx ctx = {
        .candidates = candidates,
        .count = cand_count,
        .next_zorder = 0,
    };
    EnumWindows(enum_windows_cb, (LPARAM)&ctx);

    size_t chosen = 0;
    bool matched_last = false;
    wchar_t last_pipe[MAX_PATH];
    if (read_last_server_pipe(last_pipe, MAX_PATH)) {
        for (size_t i = 0; i < cand_count; ++i) {
            if (_wcsicmp(candidates[i].pipe_path, last_pipe) == 0) {
                chosen = i;
                matched_last = true;
                break;
            }
        }
    }

    if (!matched_last) {
        for (size_t i = 1; i < cand_count; ++i) {
            if (candidates[i].zorder < candidates[chosen].zorder) {
                chosen = i;
            }
        }
    }

    *out_target = candidates[chosen];
    free(candidates);
    return true;
}

static bool resolve_executable(const wchar_t *exe_name, wchar_t *out_path, DWORD out_cap) {
    DWORD n = SearchPathW(NULL, exe_name, NULL, out_cap, out_path, NULL);
    if (n > 0 && n < out_cap) {
        return true;
    }
    wchar_t profile[MAX_PATH];
    DWORD pn = GetEnvironmentVariableW(L"USERPROFILE", profile, MAX_PATH);
    if (pn > 0 && pn < MAX_PATH) {
        wchar_t fallback[MAX_PATH];
        if (swprintf(fallback, MAX_PATH, L"%ls\\scoop\\shims\\%ls", profile, exe_name) > 0) {
            if (GetFileAttributesW(fallback) != INVALID_FILE_ATTRIBUTES) {
                wcsncpy(out_path, fallback, out_cap - 1);
                out_path[out_cap - 1] = L'\0';
                return true;
            }
        }
    }
    return false;
}

static void focus_window(HWND hwnd) {
    if (!hwnd) {
        return;
    }
    if (IsIconic(hwnd)) {
        ShowWindow(hwnd, SW_RESTORE);
    }
    if (SetForegroundWindow(hwnd)) {
        return;
    }

    HWND fg = GetForegroundWindow();
    DWORD cur_tid = GetCurrentThreadId();
    DWORD fg_tid = fg ? GetWindowThreadProcessId(fg, NULL) : 0;
    DWORD target_tid = GetWindowThreadProcessId(hwnd, NULL);

    if (fg_tid && fg_tid != cur_tid) {
        AttachThreadInput(cur_tid, fg_tid, TRUE);
    }
    if (target_tid && target_tid != cur_tid) {
        AttachThreadInput(cur_tid, target_tid, TRUE);
    }
    BringWindowToTop(hwnd);
    SetForegroundWindow(hwnd);
    if (target_tid && target_tid != cur_tid) {
        AttachThreadInput(cur_tid, target_tid, FALSE);
    }
    if (fg_tid && fg_tid != cur_tid) {
        AttachThreadInput(cur_tid, fg_tid, FALSE);
    }
}

static bool send_files_to_nvim(
    const wchar_t *pipe_path,
    wchar_t **files,
    int file_count,
    bool open_in_current
) {
    if (file_count == 0) {
        return true;
    }

    wchar_t nvim_path[MAX_PATH];
    if (!resolve_executable(L"nvim.exe", nvim_path, MAX_PATH)) {
        return false;
    }

    StrBuf cmd;
    sb_init(&cmd);
    sb_append_quoted_arg(&cmd, nvim_path);
    sb_append_quoted_arg(&cmd, L"--server");
    sb_append_quoted_arg(&cmd, pipe_path);
    sb_append_quoted_arg(&cmd, open_in_current ? L"--remote" : L"--remote-tab");
    for (int i = 0; i < file_count; ++i) {
        sb_append_quoted_arg(&cmd, files[i]);
    }

    STARTUPINFOW si;
    PROCESS_INFORMATION pi;
    ZeroMemory(&si, sizeof(si));
    ZeroMemory(&pi, sizeof(pi));
    si.cb = sizeof(si);

    BOOL ok = CreateProcessW(
        nvim_path,
        cmd.data,
        NULL,
        NULL,
        FALSE,
        CREATE_NO_WINDOW,
        NULL,
        NULL,
        &si,
        &pi
    );
    sb_free(&cmd);
    if (!ok) {
        return false;
    }

    DWORD wait = WaitForSingleObject(pi.hProcess, 10000);
    DWORD exit_code = 1;
    if (wait == WAIT_OBJECT_0) {
        GetExitCodeProcess(pi.hProcess, &exit_code);
    } else {
        TerminateProcess(pi.hProcess, 1);
    }

    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return exit_code == 0;
}

static bool launch_neovide(wchar_t **files, int file_count, bool wait_for_ready) {
    wchar_t neovide_path[MAX_PATH];
    if (!resolve_executable(L"neovide.exe", neovide_path, MAX_PATH)) {
        return false;
    }

    StrBuf cmd;
    sb_init(&cmd);
    sb_append_quoted_arg(&cmd, neovide_path);
    for (int i = 0; i < file_count; ++i) {
        sb_append_quoted_arg(&cmd, files[i]);
    }

    STARTUPINFOW si;
    PROCESS_INFORMATION pi;
    ZeroMemory(&si, sizeof(si));
    ZeroMemory(&pi, sizeof(pi));
    si.cb = sizeof(si);

    BOOL ok = CreateProcessW(
        neovide_path,
        cmd.data,
        NULL,
        NULL,
        FALSE,
        0,
        NULL,
        NULL,
        &si,
        &pi
    );
    sb_free(&cmd);
    if (!ok) {
        return false;
    }

    if (wait_for_ready) {
        // Wait briefly while holding the launcher mutex so simultaneous
        // Explorer opens on cold start attach to this single instance.
        Candidate ready;
        for (int attempt = 0; attempt < 80; ++attempt) {
            if (find_neovide_target(&ready)) {
                break;
            }
            Sleep(50);
        }
    }

    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return true;
}

static wchar_t *resolve_full_path(const wchar_t *path) {
    DWORD needed = GetFullPathNameW(path, 0, NULL, NULL);
    if (needed == 0) {
        return _wcsdup(path);
    }
    wchar_t *full = (wchar_t *)malloc((needed + 1) * sizeof(wchar_t));
    if (!full) {
        return _wcsdup(path);
    }
    DWORD written = GetFullPathNameW(path, needed + 1, full, NULL);
    if (written == 0 || written > needed) {
        free(full);
        return _wcsdup(path);
    }
    return full;
}

int WINAPI wWinMain(HINSTANCE hInstance, HINSTANCE hPrevInstance, PWSTR lpCmdLine, int nCmdShow) {
    (void)hInstance;
    (void)hPrevInstance;
    (void)lpCmdLine;
    (void)nCmdShow;

    int argc = 0;
    LPWSTR *argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!argv) {
        return 1;
    }

    bool force_new = false;
    bool open_in_current = false;
    bool end_of_flags = false;

    wchar_t **files = (wchar_t **)calloc((size_t)(argc > 1 ? argc - 1 : 1), sizeof(wchar_t *));
    int file_count = 0;

    for (int i = 1; i < argc; ++i) {
        if (!end_of_flags && wcscmp(argv[i], L"--") == 0) {
            end_of_flags = true;
            continue;
        }
        if (!end_of_flags && wcscmp(argv[i], L"--new") == 0) {
            force_new = true;
            continue;
        }
        if (!end_of_flags && wcscmp(argv[i], L"--current") == 0) {
            open_in_current = true;
            continue;
        }
        files[file_count++] = resolve_full_path(argv[i]);
    }
    LocalFree(argv);

    int rc = 0;
    if (force_new) {
        rc = launch_neovide(files, file_count, false) ? 0 : 1;
    } else {
        HANDLE mutex = CreateMutexW(NULL, FALSE, L"Local\\neovide-open-launcher-mutex");
        if (mutex) {
            WaitForSingleObject(mutex, 10000);
        }

        Candidate target;
        if (find_neovide_target(&target) &&
            send_files_to_nvim(target.pipe_path, files, file_count, open_in_current)) {
            focus_window(target.hwnd);
        } else {
            rc = launch_neovide(files, file_count, true) ? 0 : 1;
        }

        if (mutex) {
            ReleaseMutex(mutex);
            CloseHandle(mutex);
        }
    }

    for (int i = 0; i < file_count; ++i) {
        free(files[i]);
    }
    free(files);
    return rc;
}
