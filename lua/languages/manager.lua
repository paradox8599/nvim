-- Mason 只安装当前文件选中的工具。语言服务由 Neovim 按各自的项目根目录复用。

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

-- 刷新注册表期间也算在途。自动请求每个会话只发起一次，手动操作可以重试。
local pending, attempted = {}, {}
function M.install(name, on_done, opts)
  if pending[name] then
    if on_done then table.insert(pending[name], on_done) end
    return
  end
  if attempted[name] and not (opts and opts.retry) then
    if on_done then on_done(registry.is_installed(name)) end
    return
  end
  local waiters = { on_done }
  pending[name], attempted[name] = waiters, true
  local function finish(success)
    if pending[name] ~= waiters then return end
    pending[name] = nil
    -- 单独调度，避免一个调用方出错时丢失其他回调。
    for _, callback in ipairs(waiters) do
      vim.schedule_wrap(callback)(success)
    end
  end
  local function failed(err)
    finish(false)
    vim.notify("Mason · Failed to install " .. name .. ": " .. tostring(err), vim.log.levels.ERROR)
  end
  local function install()
    local ok, pkg = pcall(registry.get_package, name)
    if not ok then
      vim.notify(
        "Mason · Package not found: " .. name .. ". Run :MasonUpdate",
        vim.log.levels.WARN
      )
      return finish(false)
    end
    -- 用户已从 Mason 发起安装时，等同一个任务结束。
    if pkg:is_installing() then
      local handle = pkg:get_install_handle():get()
      handle:once("closed", vim.schedule_wrap(function() finish(pkg:is_installed()) end))
      return
    end
    if pkg:is_uninstalling() then return finish(false) end
    if pkg:is_installed() then return finish(true) end
    local started, err = pcall(pkg.install, pkg, {}, vim.schedule_wrap(finish))
    if not started then failed(err) end
  end
  local ok, err = pcall(registry.refresh, vim.schedule_wrap(install))
  if not ok then failed(err) end
end

local servers = require "languages.servers"
local node = require "languages.node"

-- 格式化器和 ShellCheck 只检查命令。Ruff、Biome 同时承担检查和格式化时只查一次。
local function cli(buf, name)
  local cmd = vim.tbl_contains(node.formatters, name) and node.command(buf, name) or name
  if vim.fn.executable(cmd) == 0 then M.install(name) end
end

local function available(buf, name, spec, root)
  -- Astro 依赖 TS 的 JavaScript API。只有 TS 7 时需要 Mason 包附带的兼容 SDK。
  if name == "astro" and not registry.is_installed(spec.package) then
    local sdk = require("lspconfig.util").get_typescript_server_path(root)
    if sdk == "" or not vim.uv.fs_stat(vim.fs.joinpath(sdk, "typescript.js")) then return false end
  end
  if spec.project_bin then return node.server(root or node.root(buf, name), name, spec) ~= nil end
  return vim.fn.executable(spec.cmd or spec.package or name) == 1
end

function M.ensure(buf, tools)
  local format = tools.format == "ruff_format" and "ruff" or tools.format
  if format and format ~= tools.lint then cli(buf, format) end

  -- 每次 enable 都会重新检查所有已打开的缓冲区，一起启用本次选中的服务。
  local enable = {}
  local function server(name, root)
    if not name then return end
    local spec = servers[name]
    if not spec then return cli(buf, name) end
    if spec.requires and vim.fn.executable(spec.requires) == 0 then
      vim.notify_once(name .. " requires " .. spec.requires .. " on PATH", vim.log.levels.WARN)
    elseif available(buf, name, spec, root) then
      if not vim.lsp.is_enabled(name) then table.insert(enable, name) end
    elseif spec.system then
      vim.notify_once("nixd not found · Add nixd to your Nix environment", vim.log.levels.INFO)
    else
      M.install(spec.package or name)
    end
  end
  server(tools.lint, tools.lint_root)
  for name, root in pairs(tools.extra or {}) do
    server(name, root)
  end
  if tools.server == "tsc" then
    node.typescript(buf, tools.root, function(cmd, err)
      if err then
        vim.notify_once(err, vim.log.levels.WARN)
      elseif not cmd then
        M.install "tsc"
      elseif not vim.lsp.is_enabled "tsc" then
        vim.lsp.enable "tsc"
      end
    end)
  else
    server(tools.server, tools.root)
  end
  if #enable > 0 then vim.lsp.enable(enable) end
end

return M
