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

-- 服务名、命令名和 Mason 包名多数相同，只列出例外。
local packages = {
  eslint = "eslint-lsp",
  lua_ls = "lua-language-server",
  denols = "deno",
  ruff_format = "ruff",
  jsonls = "json-lsp",
  yamlls = "yaml-language-server",
}
local commands = {
  eslint = "vscode-eslint-language-server",
  jsonls = "vscode-json-language-server",
  basedpyright = "basedpyright-langserver",
  pyright = "pyright-langserver",
}

-- 安装前也检查项目本地的 Node 工具。具体启动路径由 Conform 和 nvim-lspconfig 选择。
local function available(buf, name, cmd)
  if vim.fn.executable(cmd) == 1 then return true end
  -- jsonls 和 yamlls 只从工作区根目录启动本地命令，其他层级的安装不能替代它。
  if name == "jsonls" or name == "yamlls" then
    local root = vim.fs.root(buf, ".git") or vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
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

-- 优先复用已可执行的工具。
function M.ensure(buf, tools)
  for role, name in pairs(tools) do
    if name then
      local package = packages[name] or name
      local cmd = commands[name] or package
      if not available(buf, name, cmd) then
        M.install(package)
      elseif name == "tsc" and not vim.lsp.is_enabled(name) then
        -- 旧版 tsc 只有编译器。先让上游预设检查项目和 PATH 中是否有支持 --lsp 的版本。
        local found = false
        local root = (vim.lsp.config.tsc or {}).root_dir
        if type(root) == "function" then root(buf, function() found = true end) end
        if found then
          vim.lsp.enable(name)
        else
          M.install(package)
        end
      elseif role ~= "format" and not vim.lsp.is_enabled(name) then
        vim.lsp.enable(name)
      end
    end
  end
end

return M
