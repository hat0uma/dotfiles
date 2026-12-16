-- font
-- vim.o.guifont = "UDEV Gothic,Symbols Nerd Font Mono,Twemoji Mozilla:h11"
-- vim.o.guifont = "Sarasa Term J,Symbols Nerd Font Mono,Twemoji Mozilla:h11"
vim.o.guifont = table.concat({
  -- "PlemolJP",
  -- "PlemolJP Console",
  -- "Sarasa Term J"
  "UDEV Gothic",
  "Symbols Nerd Font Mono",
  "Noto Color Emoji",
}, ",") .. ":h14"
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
    local id, err = vima.browser.open({ url = path })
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
    }, nil
  end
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
