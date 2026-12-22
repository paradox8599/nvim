-- Mason 只安装当前文件选中的工具。语言服务由 Neovim 按各自的项目根目录复用。
vim.pack.add({
  { src = "https://github.com/mason-org/mason.nvim", version = vim.version.range "2.x" },
  { src = "https://github.com/mason-org/mason-lspconfig.nvim", version = vim.version.range "2.x" },
  { src = "https://github.com/neovim/nvim-lspconfig", version = vim.version.range "2.x" },
}, { load = false })

-- 只把本配置安装的工具加入当前 Neovim 的 PATH。
require("mason").setup()
local registry = require "mason-registry"

require "languages.lsp"

-- 同一会话只尝试安装一次。下载失败时仍可从 :Mason 手动重试。
local requested = {}
local function install(name)
  if requested[name] then return end
  requested[name] = true
  registry.refresh(vim.schedule_wrap(function()
    local ok, pkg = pcall(registry.get_package, name)
    if not ok then
      vim.notify(
        "Mason 找不到 " .. name .. "，可用 :MasonUpdate 刷新目录",
        vim.log.levels.WARN
      )
      return
    end
    if pkg:is_installed() or pkg:is_installing() or pkg:is_uninstalling() then return end
    pkg:install(
      {},
      vim.schedule_wrap(function(success)
        if not success then
          vim.notify(name .. " 安装失败，详见 :MasonLog", vim.log.levels.WARN)
        end
      end)
    )
  end))
end

-- 服务名、命令名和 Mason 包名多数相同，只列出例外。
local packages =
  { eslint = "eslint-lsp", lua_ls = "lua-language-server", denols = "deno", ruff_format = "ruff" }
local commands = {
  eslint = "vscode-eslint-language-server",
  basedpyright = "basedpyright-langserver",
  pyright = "pyright-langserver",
}
local M = {}

-- 安装前也检查项目本地的 Node 工具。具体启动路径由 Conform 和 nvim-lspconfig 选择。
local function available(buf, name, cmd)
  if vim.fn.executable(cmd) == 1 then return true end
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
        install(package)
      elseif name == "tsc" and not vim.lsp.is_enabled(name) then
        -- 旧版 tsc 只有编译器。先让上游预设检查项目和 PATH 中是否有支持 --lsp 的版本。
        local found = false
        local root = (vim.lsp.config.tsc or {}).root_dir
        if type(root) == "function" then root(buf, function() found = true end) end
        if found then
          vim.lsp.enable(name)
        else
          install(package)
        end
      elseif role ~= "format" and not vim.lsp.is_enabled(name) then
        vim.lsp.enable(name)
      end
    end
  end
end

return M
