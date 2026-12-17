local bundle_path = vim.fs.joinpath(vim.fn.stdpath("data"), "mason/packages/powershell-editor-services")

local function make_cmd()
  local shell = "pwsh"
  if vim.fn.executable(shell) ~= 1 then
    return nil, string.format("Executable '%s' not found in system PATH.", shell)
  end
  local script = string.format("%s/PowerShellEditorServices/Start-EditorServices.ps1", bundle_path)
  local temp_path = vim.fn.stdpath("cache")
  local command = string.format(
    "& '%s' -LogPath '%s/powershell_es.log' -SessionDetailsPath '%s/powershell_es.session.json' -FeatureFlags @() -AdditionalModules @() -HostName nvim -HostProfileId 0 -HostVersion 1.0.0 -Stdio -LogLevel Information",
    script,
    temp_path,
    temp_path
  )
  return { shell, "-NoLogo", "-NoProfile", "-Command", command }, nil
end

---@type vim.lsp.Config
return {
  cmd = function(dispatchers)
    local cmd, err = make_cmd()
    if not cmd then
      vim.notify("[powershell_es] " .. err, vim.log.levels.ERROR)
      return {
        request = function() end,
        notify = function() end,
        is_closing = function()
          return true
        end,
        terminate = function() end,
      }
    end
    return vim.lsp.rpc.start(cmd, dispatchers)
  end,
  filetypes = { "ps1" },
  root_markers = { "PSScriptAnalyzerSettings.psd1", ".git" },
  init_options = {
    enableProfileLoading = false,
  },
  on_attach = function(client, _)
    client.server_capabilities.semanticTokensProvider = nil
  end,
}
