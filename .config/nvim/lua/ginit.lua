-- font
-- vim.o.guifont = "UDEV Gothic,Symbols Nerd Font Mono,Twemoji Mozilla:h11"
-- vim.o.guifont = "Sarasa Term J,Symbols Nerd Font Mono,Twemoji Mozilla:h11"
-- vim.o.guifont = table.concat({
--   "UDEV Gothic",
--   "Symbols Nerd Font Mono",
--   "Noto Color Emoji",
-- }, ",") .. ":h14"
vim.o.guifont = table.concat({ "Maple Mono NFP JPCustom", "Noto Color Emoji" }, ",") .. ":h14"
vim.o.guifontwide = vim.o.guifont

-- enable mouse
vim.o.mouse = "a"

if vim.g.vima then
  local system_open = vim.ui.open
  vim.ui.open = function(path, opts)
    if (opts and opts.cmd) or type(path) ~= "string" or not path:match("^[Hh][Tt][Tt][Pp][Ss]?://") then
      return system_open(path, opts)
    end
    local ok, vima = pcall(require, "vima")
    if not ok or not vima.is_attached() then
      return system_open(path, opts)
    end

    vim.cmd.vsplit()
    local winid = vim.api.nvim_get_current_win()
    local id, err = vima.browser.open({ url = path, mode = "pane", winid = winid })
    if not id then
      return nil, err
    end
    -- gx and LSP showDocument wait for the launcher, not the browser window.
    return {
      wait = function()
        return { code = 0, signal = 0 }
      end,
      is_closing = function()
        return true
      end,
    },
      nil
  end

  vim.api.nvim_create_autocmd("FileType", {
    pattern = "vima-browser",
    callback = function(ev)
      local browser = require("vima.browser")
      local function bid()
        return browser.get_by_buf(ev.buf)
      end
      local function map(lhs, fn, desc)
        vim.keymap.set("n", lhs, function()
          local id = bid()
          if id then
            fn(id)
          end
        end, { buffer = ev.buf, silent = true, desc = desc })
      end

      -- フォーカス（戻る時は Ctrl+\）
      map("i", browser.focus, "Focus browser")
      map("<CR>", browser.focus, "Focus browser")

      -- スクロール（非フォーカス時のまま閲覧）
      map("j", function(id)
        browser.scroll(id, { dy = 2 })
      end, "Scroll down")
      map("k", function(id)
        browser.scroll(id, { dy = -2 })
      end, "Scroll up")
      map("d", function(id)
        browser.scroll(id, { dy = 8 })
      end, "Scroll half page down")
      map("u", function(id)
        browser.scroll(id, { dy = -8 })
      end, "Scroll half page up")
      map("gg", function(id)
        browser.scroll(id, { to = "top" })
      end, "Scroll to top")
      map("G", function(id)
        browser.scroll(id, { to = "bottom" })
      end, "Scroll to bottom")

      -- リンクヒント（Vimium 風）
      map("f", browser.hints, "Link hints")
      map("F", function(id)
        browser.hints(id, {
          only_links = true,
          action = function(target)
            if target.href then
              browser.open({ url = target.href, layout = "vsplit" })
            end
          end,
        })
      end, "Open link hint in vsplit")
      map("yf", function(id)
        browser.hints(id, {
          only_links = true,
          action = function(target)
            if target.href then
              vim.fn.setreg("+", target.href)
              vim.fn.setreg('"', target.href)
              vim.notify("Yanked: " .. target.href)
            end
          end,
        })
      end, "Yank link hint URL")

      -- 履歴・リロード・URL 操作
      map("h", browser.go_back, "Browser back")
      map("l", browser.go_forward, "Browser forward")
      map("r", browser.reload, "Reload page")
      map("o", function(id)
        local info = browser.get(id)
        vim.ui.input({ prompt = "URL: ", default = info and info.url or "https://" }, function(url)
          if url and url ~= "" then
            browser.navigate(id, url)
          end
        end)
      end, "Open URL")
      map("yy", function(id)
        local info = browser.get(id)
        if info and info.url ~= "" then
          vim.fn.setreg("+", info.url)
          vim.fn.setreg('"', info.url)
          vim.notify("Yanked: " .. info.url)
        end
      end, "Yank URL")

      -- ズーム・別ウィンドウ化
      map("C-;", function(id)
        browser.zoom(id, 0.1)
      end, "Zoom in")
      map("C-+", function(id)
        browser.zoom(id, -0.1)
      end, "Zoom out")
      map("0", browser.reset_zoom, "Reset zoom")
      map("W", browser.detach, "Detach browser to OS window")
    end,
  })
end

if vim.g.neovide then
  local group = vim.api.nvim_create_augroup("neovide-setup", {})

  -- set title bar colors
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      local bg = vim.api.nvim_get_hl(0, { id = vim.api.nvim_get_hl_id_by_name("Normal") }).bg
      vim.g.neovide_title_background_color = string.format("%x", bg)
    end,
  })

  -- toggle fullscreen
  vim.api.nvim_create_user_command("Fullscreen", function()
    vim.g.neovide_fullscreen = not vim.g.neovide_fullscreen
  end, {})
end

---@param count integer
local function increase_font_size(count)
  local guifont_splited = vim.split(vim.o.guifont, ":h")
  local name, size = guifont_splited[1], guifont_splited[2]
  if not size then
    print("not supported. ", vim.o.guifont)
    return
  end
  local next_size = math.ceil(tonumber(size) + count)
  vim.o.guifont = string.format("%s:h%d", name, next_size)
end

vim.api.nvim_create_user_command("FontSizeIncrease", function(opts)
  local count = opts.fargs[1] and tonumber(opts.fargs[1]) or 1
  increase_font_size(count)
end, { nargs = "?" })

vim.keymap.set({ "n", "i" }, "<C-+>", "<Cmd>FontSizeIncrease 1<CR>", { silent = true })
vim.keymap.set({ "n", "i" }, "<C-->", "<Cmd>FontSizeIncrease -1<CR>", { silent = true })
