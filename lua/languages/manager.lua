-- Mason 只安装当前文件选中的工具。语言服务由 Neovim 按各自的项目根目录复用。
vim.pack.add({
  { src = "https://github.com/mason-org/mason.nvim", version = vim.version.range "2.x" },
  { src = "https://github.com/mason-org/mason-lspconfig.nvim", version = vim.version.range "2.x" },
  { src = "https://github.com/neovim/nvim-lspconfig", version = vim.version.range "2.x" },
}, { load = false })

-- 只把本配置安装的工具加入当前 Neovim 的 PATH。
require("mason").setup()
local registry = require "mason-registry"

-- 预设自动安装和 :Mason 手动安装共用一条进度提示，按包名区分并发任务。
local feedback = require "ui.feedback"
local installing = {}
registry:on("package:install:handle", function(handle)
  local name = handle.package.name
  installing[name] = feedback.start("Mason · Installing " .. name)
end)

-- 安装器可能在异步回调中结束，切回主循环再更新界面。
local function installed(pkg, err)
  local task = installing[pkg.name]
  if not task then return end
  installing[pkg.name] = nil
  local status = err and "Failed to install " or "Installed "
  feedback.finish(task, "Mason · " .. status .. pkg.name, err)
end
registry:on("package:install:success", vim.schedule_wrap(function(pkg) installed(pkg) end))
registry:on(
  "package:install:failed",
  vim.schedule_wrap(function(pkg) installed(pkg, "See :MasonLog") end)
)

require "languages.lsp"

local M = {}

-- 同一会话只自动安装一次，失败后可从 :Mason 手动重试。
local requested = {}
function M.install(name, on_done)
  if requested[name] then
    if on_done then on_done(false) end
    return
  end
  requested[name] = true
  registry.refresh(vim.schedule_wrap(function()
    local ok, pkg = pcall(registry.get_package, name)
    if not ok then
      vim.notify(
        "Mason · Package not found: " .. name .. ". Run :MasonUpdate",
        vim.log.levels.WARN
      )
      if on_done then on_done(false) end
      return
    end
    -- 用户已从 Mason 发起安装时，等同一个任务结束。
    if pkg:is_installing() then
      if on_done then
        local handle = pkg:get_install_handle():get()
        handle:once("closed", vim.schedule_wrap(function() on_done(pkg:is_installed()) end))
      end
      return
    end
    if pkg:is_installed() or pkg:is_uninstalling() then
      if on_done then on_done(pkg:is_installed()) end
      return
    end
    pkg:install(
      {},
      vim.schedule_wrap(function(success)
        if on_done then on_done(success) end
      end)
    )
  end))
end

local servers = require "languages.servers"

-- 安装前也检查项目本地的 Node 工具。具体启动路径由 Conform 和 nvim-lspconfig 选择。
local function available(buf, name, cmd, root, spec)
  -- Astro 依赖 TS 的 JavaScript API。只有 TS 7 时需要 Mason 包附带的兼容 SDK。
  if name == "astro" and not registry.is_installed(spec.package) then
    local sdk = require("lspconfig.util").get_typescript_server_path(root)
    if sdk == "" or not vim.uv.fs_stat(vim.fs.joinpath(sdk, "typescript.js")) then return false end
  end
  if vim.fn.executable(cmd) == 1 then return true end
  -- 这些服务只从语言服务的工作区根目录启动本地命令。
  if spec.project_bin then
    root = root
      or vim.fs.root(buf, vim.lsp.config[name].root_markers or ".git")
      or vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
    return vim.fn.executable(vim.fs.joinpath(root, "node_modules", ".bin", cmd)) == 1
  end
  if not vim.tbl_contains({ "prettier", "biome", "tsc", "oxlint", "eslint" }, name) then
    return false
  end
  for dir in vim.fs.parents(vim.api.nvim_buf_get_name(buf)) do
    if vim.fn.executable(vim.fs.joinpath(dir, "node_modules", ".bin", cmd)) == 1 then
      return true
    end
  end
  return false
end

-- 检查工具链，避免反复尝试安装无法使用的服务。
local function ensure(buf, name, root, formatter)
  if not name then return end
  local spec = servers[name] or {}
  local required = spec.requires
  if required and vim.fn.executable(required) == 0 then
    vim.notify_once(name .. " requires " .. required .. " on PATH", vim.log.levels.WARN)
    return
  end
  local package = spec.package or (name == "ruff_format" and "ruff" or name)
  if not available(buf, name, spec.cmd or package, root, spec) then
    if spec.system then
      vim.notify_once("nixd not found · Add nixd to your Nix environment", vim.log.levels.INFO)
      return
    end
    return M.install(package)
  end
  if formatter or not servers[name] or vim.lsp.is_enabled(name) then return end
  -- 旧版 tsc 只有编译器。先让上游预设检查是否有支持 --lsp 的版本。
  if name == "tsc" then
    local found = false
    local detect = (vim.lsp.config.tsc or {}).root_dir
    if type(detect) == "function" then detect(buf, function() found = true end) end
    if not found then return M.install(package) end
  end
  vim.lsp.enable(name)
end

-- 只有语言服务需要启用；ShellCheck 和外部格式化器只需在 PATH 中可用。
function M.ensure(buf, tools)
  ensure(buf, tools.format, nil, true)
  ensure(buf, tools.lint)
  for name, root in pairs(tools.extra or {}) do
    ensure(buf, name, root)
  end
  ensure(buf, tools.server, tools.root)
end

return M
