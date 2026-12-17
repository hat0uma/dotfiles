local function get_jdtls_jvm_args()
  local env = os.getenv("JDTLS_JVM_ARGS")
  local args = {}
  for a in string.gmatch(env or "", "%S+") do
    args[#args + 1] = "--jvm-arg=" .. a
  end
  return unpack(args)
end

local root_markers1 = { "mvnw", "gradlew", "settings.gradle", "settings.gradle.kts", ".git" }
local root_markers2 = { "build.xml", "pom.xml", "build.gradle", "build.gradle.kts" }

---@type vim.lsp.Config
return {
  cmd = function(dispatchers, config)
    local data_dir = vim.fn.stdpath("cache") .. "/jdtls/workspace"
    if config.root_dir then
      data_dir = data_dir .. "/" .. vim.fn.fnamemodify(config.root_dir, ":p:h:t")
    end
    return vim.lsp.rpc.start({ "jdtls", "-data", data_dir, get_jdtls_jvm_args() }, dispatchers, {
      cwd = config.cmd_cwd,
      env = config.cmd_env,
      detached = config.detached,
    })
  end,
  filetypes = { "java" },
  root_markers = { root_markers1, root_markers2 },
  init_options = {},
}
