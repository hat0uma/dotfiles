local capabilities

-- Map configured servers (excluding gopls, managed by go.nvim) to their
-- nvim-lspconfig filetypes so servers are configured/enabled on demand.
-- If you add a new server in lua/plugins/lsp/server.lua, add its filetypes here.
local SERVER_FILETYPES = {
  astro = { "astro" },
  bashls = { "bash", "sh" },
  biome = {
    "astro",
    "css",
    "graphql",
    "html",
    "javascript",
    "javascriptreact",
    "json",
    "jsonc",
    "markdown",
    "svelte",
    "typescript",
    "typescriptreact",
    "vue",
    "yaml",
  },
  clangd = { "c", "c.doxygen", "cpp", "cpp.doxygen", "objc", "objcpp", "cuda" },
  cssls = { "css", "scss", "less" },
  denols = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
  dockerls = { "dockerfile" },
  emmylua_ls = { "lua" },
  eslint = {
    "javascript",
    "javascriptreact",
    "typescript",
    "typescriptreact",
    "vue",
    "svelte",
    "astro",
    "htmlangular",
  },
  hls = { "haskell", "lhaskell" },
  html = { "html" },
  jdtls = { "java" },
  jsonls = { "json", "jsonc" },
  marksman = { "markdown", "markdown.mdx" },
  powershell_es = { "ps1" },
  pyright = { "python" },
  roslyn_ls = { "cs" },
  ruff = { "python" },
  rust_analyzer = { "rust" },
  vimls = { "vim" },
}

local FT_TO_SERVERS = {}
for server, fts in pairs(SERVER_FILETYPES) do
  for _, ft in ipairs(fts) do
    FT_TO_SERVERS[ft] = FT_TO_SERVERS[ft] or {}
    table.insert(FT_TO_SERVERS[ft], server)
  end
end

local cargo_executable
local rust_sysroot_cache = {}
local rust_workspace_cache = {}

local function inspect_cargo_toml(path)
  local f = io.open(path, "r")
  if not f then
    return false, false
  end
  local has_workspace = false
  local has_exclude = false
  local in_workspace = false
  for line in f:lines() do
    if not line:match("^%s*#") then
      if line:match("^%s*%[workspace%]%s*$") or line:match("^%s*%[workspace%]%s*#") then
        has_workspace = true
        in_workspace = true
      elseif line:match("^%s*%[workspace%.") then
        has_workspace = true
        in_workspace = false
      elseif line:match("^%s*%[%s*[%a_]") or line:match("^%s*%[%[[%a_]") then
        in_workspace = false
      elseif in_workspace and line:match("^%s*exclude%s*=") then
        has_exclude = true
      end
    end
  end
  f:close()
  return has_workspace, has_exclude
end

local function find_cargo_workspace_fast(cargo_crate_dir)
  local crate_ws, _ = inspect_cargo_toml(cargo_crate_dir .. "/Cargo.toml")
  if crate_ws then
    return vim.fs.normalize(cargo_crate_dir), false
  end
  local dir = cargo_crate_dir
  while true do
    local parent = vim.fs.dirname(dir)
    if not parent or parent == dir then
      break
    end
    local parent_toml = parent .. "/Cargo.toml"
    if vim.uv.fs_stat(parent_toml) then
      local has_ws, has_exclude = inspect_cargo_toml(parent_toml)
      if has_ws then
        if has_exclude then
          return nil, true
        end
        return vim.fs.normalize(parent), false
      end
    end
    dir = parent
  end
  return vim.fs.normalize(cargo_crate_dir), false
end

local function resolve_cargo_root(fname, deliver)
  local cargo_crate_dir = vim.fs.root(fname, { "Cargo.toml" })
  if cargo_crate_dir == nil then
    deliver(
      vim.fs.root(fname, { "rust-project.json" })
        or vim.fs.dirname(vim.fs.find(".git", { path = fname, upward = true })[1])
    )
    return
  end

  if rust_workspace_cache[cargo_crate_dir] then
    deliver(rust_workspace_cache[cargo_crate_dir])
    return
  end

  local fast_root, needs_metadata = find_cargo_workspace_fast(cargo_crate_dir)
  if not needs_metadata and fast_root then
    rust_workspace_cache[cargo_crate_dir] = fast_root
    deliver(fast_root)
    return
  end

  local cmd = {
    "cargo",
    "metadata",
    "--no-deps",
    "--format-version",
    "1",
    "--manifest-path",
    cargo_crate_dir .. "/Cargo.toml",
  }
  vim.system(cmd, { text = true }, function(output)
    if output.code == 0 then
      local workspace_root
      if output.stdout then
        local ok, result = pcall(vim.json.decode, output.stdout)
        if ok and type(result) == "table" and result.workspace_root then
          workspace_root = vim.fs.normalize(result.workspace_root)
        end
      end
      local resolved = workspace_root or vim.fs.normalize(cargo_crate_dir)
      rust_workspace_cache[cargo_crate_dir] = resolved
      vim.schedule(function()
        deliver(resolved)
      end)
    else
      vim.schedule(function()
        vim.notify(("[rust_analyzer] cmd failed with code %d: %s\n%s"):format(output.code, cmd[1], output.stderr or ""))
      end)
    end
  end)
end

local function rust_analyzer_root_dir(bufnr, on_dir)
  if cargo_executable == nil then
    cargo_executable = vim.fn.executable("cargo") == 1
    if not cargo_executable then
      vim.notify_once("[rust_analyzer] cargo not found.", vim.log.levels.WARN)
    end
  end
  if not cargo_executable then
    return
  end

  local fname = vim.api.nvim_buf_get_name(bufnr)
  local function deliver(dir)
    if dir == nil then
      return
    end
    if vim.v.vim_did_enter == 1 and not vim.tbl_contains(vim.v.argv, "--headless") then
      vim.schedule(function()
        if vim.api.nvim_buf_is_valid(bufnr) then
          on_dir(dir)
        end
      end)
    else
      on_dir(dir)
    end
  end

  local clients = vim.lsp.get_clients({ name = "rust_analyzer" })
  if #clients > 0 then
    local reuse_root = clients[#clients].config.root_dir
    if reuse_root then
      local under_active_root = false
      for _, c in ipairs(clients) do
        if c.config.root_dir and vim.fs.relpath(c.config.root_dir, fname) then
          under_active_root = true
          break
        end
      end
      if not under_active_root then
        local user_home = vim.fs.normalize(vim.env.HOME or vim.env.USERPROFILE or vim.fn.expand("~"))
        local cargo_home = os.getenv("CARGO_HOME") or user_home .. "/.cargo"
        local rustup_home = os.getenv("RUSTUP_HOME") or user_home .. "/.rustup"
        local user_sysroot_src = vim.tbl_get(vim.lsp.config["rust_analyzer"], "settings", "rust-analyzer", "cargo", "sysrootSrc")
        for _, item in ipairs({
          rustup_home .. "/toolchains",
          cargo_home .. "/registry/src",
          cargo_home .. "/git/checkouts",
          user_sysroot_src,
        }) do
          if item and vim.fs.relpath(item, fname) then
            deliver(reuse_root)
            return
          end
        end

        local sysroot = vim.tbl_get(vim.lsp.config["rust_analyzer"], "settings", "rust-analyzer", "cargo", "sysroot")
        if sysroot then
          if vim.fs.relpath(vim.fs.joinpath(sysroot, "lib/rustlib/src/rust/library"), fname) then
            deliver(reuse_root)
            return
          end
        else
          local cwd = vim.fn.getcwd()
          local cached = rust_sysroot_cache[cwd]
          if cached ~= nil then
            if cached and vim.fs.relpath(vim.fs.joinpath(cached, "lib/rustlib/src/rust/library"), fname) then
              deliver(reuse_root)
              return
            end
          else
            vim.system({ "rustc", "--print", "sysroot" }, { text = true }, function(result)
              local val = (result.code == 0 and result.stdout) and vim.trim(result.stdout) or false
              rust_sysroot_cache[cwd] = val
              vim.schedule(function()
                if not vim.api.nvim_buf_is_valid(bufnr) then
                  return
                end
                if val and vim.fs.relpath(vim.fs.joinpath(val, "lib/rustlib/src/rust/library"), fname) then
                  on_dir(reuse_root)
                else
                  resolve_cargo_root(fname, function(dir)
                    if dir ~= nil and vim.api.nvim_buf_is_valid(bufnr) then
                      on_dir(dir)
                    end
                  end)
                end
              end)
            end)
            return
          end
        end
      end
    end
  end

  resolve_cargo_root(fname, deliver)
end

local function server_opts(name)
  local servers = require("plugins.lsp.server").configurations
  local opts = vim.tbl_deep_extend("force", { capabilities = capabilities }, servers[name])
  if name == "rust_analyzer" and opts.root_dir == nil then
    opts.root_dir = rust_analyzer_root_dir
  end
  return opts
end

local base_setup_done = false
local lsp_core_ready = false
local enabled_servers = {}
local unknown_servers_checked = false

local function ensure_base_setup()
  if base_setup_done then
    return
  end
  base_setup_done = true
  require("plugins.lsp.keymap").global_map()
  require("plugins.lsp.diagnostic").setup()
end

local function servers_for_ft(ft)
  if ft == "" then
    return nil
  end
  local direct = FT_TO_SERVERS[ft]
  if direct then
    return direct
  end
  if not ft:find(".", 1, true) then
    return nil
  end
  local seen = {}
  local result = {}
  for part in vim.gsplit(ft, ".", { plain = true, trimempty = true }) do
    for _, server in ipairs(FT_TO_SERVERS[part] or {}) do
      if not seen[server] then
        seen[server] = true
        table.insert(result, server)
      end
    end
  end
  return #result > 0 and result or nil
end

local function enable_servers(names)
  if not lsp_core_ready then
    require("lazy").load({ plugins = { "nvim-lspconfig" } })
  end
  local configs = require("plugins.lsp.server").configurations
  local to_enable = {}
  for _, name in ipairs(names) do
    if name ~= "gopls" and not enabled_servers[name] and configs[name] ~= nil then
      vim.lsp.config(name, server_opts(name))
      enabled_servers[name] = true
      table.insert(to_enable, name)
    end
  end
  if not unknown_servers_checked then
    unknown_servers_checked = true
    for name in pairs(configs) do
      if name ~= "gopls" and SERVER_FILETYPES[name] == nil and not enabled_servers[name] then
        vim.lsp.config(name, server_opts(name))
        enabled_servers[name] = true
        table.insert(to_enable, name)
      end
    end
  end
  if #to_enable > 0 then
    vim.lsp.enable(to_enable)
    -- A headless command can run the event loop before VimEnter.
    if vim.v.vim_did_enter == 0 and vim.fn.did_filetype() == 0 then
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype ~= "" then
          vim.api.nvim_exec_autocmds("FileType", { group = "nvim.lsp.enable", buffer = buf, modeline = false })
        end
      end
    end
  end
end

local function ensure_for_ft(ft)
  local matching = servers_for_ft(ft)
  if not matching then
    return
  end
  for _, server in ipairs(matching) do
    if not enabled_servers[server] then
      enable_servers(matching)
      return
    end
  end
end

local function ensure_for_loaded_buffers()
  local seen = {}
  local pending = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      local matching = servers_for_ft(vim.bo[buf].filetype)
      if matching then
        for _, server in ipairs(matching) do
          if not enabled_servers[server] and not seen[server] then
            seen[server] = true
            table.insert(pending, server)
          end
        end
      end
    end
  end
  if #pending > 0 then
    enable_servers(pending)
  end
end

return {
  {
    "p00f/clangd_extensions.nvim",
    ft = { "c", "cpp", "objc", "objcpp", "cuda" },
    dependencies = { "neovim/nvim-lspconfig" },
    cond = not vim.g.vscode,
    opts = {},
  },
  "Hoffs/omnisharp-extended-lsp.nvim",
  "b0o/schemastore.nvim",
  {
    "pmizio/typescript-tools.nvim",
    ft = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
    dependencies = { "neovim/nvim-lspconfig", "nvim-lua/plenary.nvim" },
    cond = not vim.g.vscode,
    config = function()
      require("typescript-tools").setup({
        config = {
          root_dir = require("lspconfig").util.root_pattern({ "tsconfig.json", "package.json" }),
        },
      })
    end,
  },
  {
    "williamboman/mason.nvim",
    init = function()
      local root = vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
      local bin = vim.fs.joinpath(root, "bin")
      if vim.fn.isdirectory(bin) == 0 then
        return
      end

      -- typescript-tools also uses MASON to find the bundled tsserver.js.
      vim.env.MASON = root
      local sep = rc.sys.is_windows and ";" or ":"
      local path = vim.env.PATH or ""
      local function normalize(entry)
        entry = entry:gsub("[/\\]+$", "")
        return rc.sys.is_windows and entry:gsub("\\", "/"):lower() or entry
      end
      local target = normalize(bin)
      for entry in vim.gsplit(path, sep, { plain = true }) do
        if normalize(entry) == target then
          return
        end
      end
      vim.env.PATH = bin .. sep .. path
    end,
    config = function()
      require("mason").setup({ PATH = vim.env.MASON and "skip" or "prepend" })
    end,
    cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUninstallAll", "MasonUpdate", "MasonLog" },
  },
  {
    "folke/lazydev.nvim",
    ft = "lua", -- only load on lua files
    opts = {
      library = {
        { path = "wezterm-types", mods = { "wezterm" } },
        "plenary.nvim",
        { path = vim.fn.stdpath("config") .. "/lua/rc", words = { "rc" } },
      },
    },
  },
  { "DrKJeff16/wezterm-types", lazy = true },
  {
    "folke/neoconf.nvim",
    config = function()
      require("neoconf").setup({
        import = {
          vscode = false,
          coc = false,
          nlsp = false,
        },
      })
    end,
  },
  {
    "ray-x/go.nvim",
    cond = not vim.g.vscode,
    config = function()
      if vim.fn.executable("gopls") == 1 then
        require("go").setup({
          lsp_cfg = server_opts("gopls"),
          lsp_keymaps = false,
          diagnostic_hdlr = false,
        })
      else
        vim.lsp.config("gopls", server_opts("gopls"))
        vim.lsp.enable("gopls")
      end
    end,
    build = function()
      -- require("go.install").update_all_sync()
    end,
    ft = { "go", "gomod" },
    dependencies = {
      "ray-x/guihua.lua",
      "neovim/nvim-lspconfig",
      "nvim-treesitter/nvim-treesitter",
    },
  },
  {
    -- F# support
    "ionide/Ionide-vim",
    ft = { "fsharp", "fsharp_project" },
    config = function() end,
  },
  {
    "smjonas/inc-rename.nvim",
    config = function()
      require("inc_rename").setup()
    end,
  },
  {
    "neovim/nvim-lspconfig",
    cmd = { "InlayHintsToggle" },
    init = function()
      vim.api.nvim_create_autocmd("User", {
        pattern = "VeryLazy",
        once = true,
        callback = function()
          ensure_base_setup()
          vim.api.nvim_create_autocmd("FileType", {
            group = vim.api.nvim_create_augroup("UserLspEnableOnDemand", { clear = true }),
            callback = function(ev)
              ensure_for_ft(ev.match)
            end,
          })
          ensure_for_loaded_buffers()
        end,
      })
    end,
    config = function()
      require("lspconfig")
      require("plugins.lsp.handlers").setup()

      capabilities = require("plugins.completion").get_lsp_capabilities()
      capabilities.textDocument.completion.completionItem.snippetSupport = true
      capabilities.textDocument.foldingRange = {
        dynamicRegistration = false,
        lineFoldingOnly = true,
      }

      -- autocmd for lsp attach
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("UserLspConfig", {}),
        callback = function(ev)
          local bufnr = ev.buf
          local client = vim.lsp.get_client_by_id(ev.data.client_id)
          assert(client, "client not found")
          -- vim.notify(string.format("  %s", client.name))

          -- attach nvim-navic
          if client.server_capabilities.documentSymbolProvider then
            require("nvim-navic").attach(client, bufnr)
          end

          -- attach codelens
          if client.server_capabilities.codeLensProvider then
            vim.lsp.codelens.enable(true, { bufnr = bufnr })
          end

          require("plugins.lsp.keymap").on_attach(client, bufnr)
        end,
      })

      ensure_base_setup()

      -- enable inlay hints
      vim.lsp.inlay_hint.enable()
      vim.api.nvim_create_user_command(
        "InlayHintsToggle",
        [[lua vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())]],
        {}
      )

      lsp_core_ready = true
      ensure_for_loaded_buffers()
    end,
    dependencies = { "neoconf.nvim" },
    cond = not vim.g.vscode,
  },
}
