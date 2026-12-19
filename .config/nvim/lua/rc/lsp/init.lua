local M = {}

local api = vim.api

--- Static server -> filetypes map matching lsp/*.lua.
---@type table<string, string[]>
local server_filetypes = {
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
  clangd = { "c", "cpp", "objc", "objcpp", "cuda" },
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
  gopls = { "go", "gomod", "gowork", "gotmpl" },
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
  vtsls = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
}

---@param filetypes string[]
---@param ft string
local function covers(filetypes, ft)
  if vim.list_contains(filetypes, ft) then
    return true
  end
  for part in vim.gsplit(ft, ".", { plain = true }) do
    if vim.list_contains(filetypes, part) then
      return true
    end
  end
  return false
end

local diag_configured = false
local function ensure_diagnostics()
  if diag_configured then
    return
  end
  diag_configured = true
  require("plugins.lsp.diagnostic").setup()
end

local runtime_ready = false
local function ensure_lsp_runtime()
  if runtime_ready then
    return
  end
  runtime_ready = true

  ensure_diagnostics()
  require("plugins.lsp.handlers").setup()
  require("rc.lsp.codelens").setup()

  local capabilities = require("plugins.completion").get_lsp_capabilities()
  capabilities.textDocument.completion.completionItem.snippetSupport = true
  capabilities.textDocument.foldingRange = {
    dynamicRegistration = false,
    lineFoldingOnly = true,
  }
  vim.lsp.config("*", { capabilities = capabilities })

  api.nvim_create_autocmd("LspAttach", {
    group = api.nvim_create_augroup("UserLspConfig", { clear = true }),
    callback = function(ev)
      local bufnr = ev.buf
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      assert(client, "client not found")

      if client.server_capabilities.documentSymbolProvider then
        require("nvim-navic").attach(client, bufnr)
      end

      if client.server_capabilities.codeLensProvider then
        require("rc.lsp.codelens").attach(client, bufnr)
      end

      require("plugins.lsp.keymap").on_attach(client, bufnr)
    end,
  })

  vim.lsp.inlay_hint.enable()

  -- Advanced LSP Progress via Snacks.notifier (loaded only when LSP sends progress)
  local progress = vim.defaulttable()
  local spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
  api.nvim_create_autocmd("LspProgress", {
    group = api.nvim_create_augroup("rc.lsp.progress", { clear = true }),
    callback = function(ev)
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      local value = ev.data.params.value
      if not client or type(value) ~= "table" then
        return
      end
      local p = progress[client.id]
      for i = 1, #p + 1 do
        if i == #p + 1 or p[i].token == ev.data.params.token then
          p[i] = {
            token = ev.data.params.token,
            msg = ("[%3d%%] %s%s"):format(
              value.kind == "end" and 100 or value.percentage or 100,
              value.title or "",
              value.message and (" **%s**"):format(value.message) or ""
            ),
            done = value.kind == "end",
          }
          break
        end
      end

      local msg = {} ---@type string[]
      progress[client.id] = vim.tbl_filter(function(v)
        return table.insert(msg, v.msg) or not v.done
      end, p)

      require("snacks").notifier.notify(table.concat(msg, "\n"), "info", {
        id = "lsp_progress_" .. client.id,
        title = client.name,
        opts = function(notif)
          notif.icon = #progress[client.id] == 0 and " "
            or spinner[math.floor(vim.uv.hrtime() / (1e6 * 80)) % #spinner + 1]
        end,
      })
    end,
  })
end

local enabled = {} ---@type table<string, true>

---@param ft string
function M.enable_for(ft)
  if ft == "" then
    return
  end
  local names = {}
  local need_lazydev = false
  for name, fts in pairs(server_filetypes) do
    if not enabled[name] and covers(fts, ft) then
      enabled[name] = true
      names[#names + 1] = name
      if name == "emmylua_ls" or name == "lua_ls" then
        need_lazydev = true
      end
    end
  end
  if #names > 0 then
    ensure_lsp_runtime()
    if need_lazydev then
      require("lazy").load({ plugins = { "lazydev.nvim" } })
    end
    vim.lsp.enable(names)
  end
end

function M.setup()
  require("plugins.lsp.keymap").global_map()

  api.nvim_create_user_command("InlayHintsToggle", function()
    ensure_lsp_runtime()
    vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
  end, {})

  local group = api.nvim_create_augroup("rc.lsp", { clear = true })

  -- Configure diagnostic signs/text as soon as any diagnostic (e.g. rc.lint) arrives.
  api.nvim_create_autocmd("DiagnosticChanged", {
    group = group,
    once = true,
    callback = ensure_diagnostics,
  })

  -- Enable matching LSP server(s) directly on FileType.
  api.nvim_create_autocmd("FileType", {
    group = group,
    callback = function(ev)
      M.enable_for(ev.match)
    end,
  })
end

return M
