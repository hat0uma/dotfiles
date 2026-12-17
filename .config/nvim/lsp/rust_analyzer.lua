local function reload_workspace(bufnr)
  local clients = vim.lsp.get_clients({ bufnr = bufnr, name = "rust_analyzer" })
  for _, client in ipairs(clients) do
    vim.notify("Reloading Cargo Workspace")
    client:request("rust-analyzer/reloadWorkspace", nil, function(err)
      if err then
        error(tostring(err))
      end
      vim.notify("Cargo workspace reloaded")
    end, 0)
  end
end

--- rust_analyzer root: the nearest Cargo.toml directory, or the closest
--- ancestor whose Cargo.toml declares [workspace]. Avoids synchronous
--- `rustc --print sysroot` / `cargo metadata` calls that block the UI.
---@param bufnr integer
---@param on_dir fun(dir?: string)
local function rust_root_dir(bufnr, on_dir)
  local fname = vim.api.nvim_buf_get_name(bufnr)
  local cargo_home = vim.fs.normalize(vim.env.CARGO_HOME or "~/.cargo")
  local rustup_home = vim.fs.normalize(vim.env.RUSTUP_HOME or "~/.rustup")
  local client = vim.lsp.get_clients({ name = "rust_analyzer" })[1]
  if client then
    for _, lib in ipairs({
      rustup_home .. "/toolchains",
      cargo_home .. "/registry/src",
      cargo_home .. "/git/checkouts",
    }) do
      if vim.fs.relpath(lib, fname) then
        return on_dir(client.config.root_dir)
      end
    end
  end

  local crate = vim.fs.root(fname, "Cargo.toml")
  if not crate then
    return on_dir(vim.fs.root(fname, { "rust-project.json", ".git" }))
  end
  local dir = crate
  repeat
    local f = io.open(dir .. "/Cargo.toml")
    if f then
      local toml = f:read("*a")
      f:close()
      if toml:match("^%s*%[workspace%]") or toml:match("\n%s*%[workspace%]") then
        return on_dir(dir)
      end
    end
    local parent = vim.fs.dirname(dir)
    local done = parent == dir
    dir = parent
  until done
  on_dir(crate)
end

---@type vim.lsp.Config
return {
  cmd = { "rust-analyzer" },
  filetypes = { "rust" },
  root_dir = rust_root_dir,
  capabilities = {
    experimental = {
      serverStatusNotification = true,
      commands = {
        commands = {
          "rust-analyzer.showReferences",
          "rust-analyzer.runSingle",
          "rust-analyzer.debugSingle",
        },
      },
    },
  },
  settings = {
    ["rust-analyzer"] = {
      lens = {
        debug = { enable = true },
        enable = true,
        implementations = { enable = true },
        references = {
          adt = { enable = true },
          enumVariant = { enable = true },
          method = { enable = true },
          trait = { enable = true },
        },
        run = { enable = true },
        updateTest = { enable = true },
      },
    },
  },
  before_init = function(init_params, config)
    if config.settings and config.settings["rust-analyzer"] then
      init_params.initializationOptions = config.settings["rust-analyzer"]
    end
    vim.lsp.commands["rust-analyzer.runSingle"] = function(command)
      local r = command.arguments[1]
      local cmd = { "cargo", unpack(r.args.cargoArgs) }
      if r.args.executableArgs and #r.args.executableArgs > 0 then
        vim.list_extend(cmd, { "--", unpack(r.args.executableArgs) })
      end
      local result = vim.system(cmd, { cwd = r.args.cwd, env = r.args.environment }):wait()
      if result.code == 0 then
        vim.notify(result.stdout or "", vim.log.levels.INFO)
      else
        vim.notify(result.stderr or "", vim.log.levels.ERROR)
      end
    end
  end,
  on_attach = function(_, bufnr)
    vim.api.nvim_buf_create_user_command(bufnr, "LspCargoReload", function()
      reload_workspace(bufnr)
    end, { desc = "Reload current cargo workspace" })
  end,
}
