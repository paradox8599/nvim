-- Node 工具只在当前仓库内向上查找。格式化、语言服务和 Mason 共用同一条边界。
local fs = vim.fs
local M = {}

-- 允许子项目共用仓库根目录的依赖，兼容 worktree 中的 .git 文件。
function M.command(buf, name)
  for dir in fs.parents(vim.api.nvim_buf_get_name(buf)) do
    -- 由 Neovim 按系统规则解析可执行文件后缀，包括 Windows 的 .cmd 和 .exe。
    local path = vim.fn.exepath(fs.joinpath(dir, "node_modules", ".bin", name))
    if path ~= "" then return path, dir end
    if vim.uv.fs_stat(fs.joinpath(dir, ".git")) then break end
  end
  return name
end

-- 上游预设可能优先匹配外层的 package.json。工作区不能越过更近的仓库根目录。
function M.root(buf, markers)
  local repo = fs.root(buf, ".git")
  local root = markers and fs.root(buf, markers)
  if repo and (not root or not fs.relpath(repo, root)) then return repo end
  return root or fs.dirname(vim.api.nvim_buf_get_name(buf))
end

-- tsc 会在选择工作区时运行 --version。先限定工作区，再检查该目录和 PATH 里的版本。
-- 仅 TypeScript 7 起支持 --lsp；按可执行文件缓存结果，避免每打开一个文件都启动进程。
local supported = {}
function M.typescript(root)
  for _, name in ipairs { "tsc", "tsgo" } do
    for _, cmd in ipairs { fs.joinpath(root, "node_modules", ".bin", name), name } do
      local path = vim.fn.exepath(cmd)
      if path ~= "" then
        if supported[path] == nil then
          local result = vim.system({ path, "--version" }, { text = true }):wait(2000)
          local version = vim.version.parse(result.stdout or "")
          supported[path] = result.code == 0 and version ~= nil and version.major >= 7
        end
        if supported[path] then return path end
      end
    end
  end
end

return M
