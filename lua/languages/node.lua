-- Node 工具只在当前仓库内向上查找。格式化、语言服务和 Mason 共用同一条边界。
local fs = vim.fs
local M = { formatters = { "prettier", "biome" } }

-- 同层按命令顺序选择。项目内都不合适才查 PATH，兼容 worktree 中的 .git 文件。
local function find(dir, names, accept)
  while true do
    for _, name in ipairs(names) do
      -- 由 Neovim 解析系统可执行文件后缀，包括 Windows 的 .cmd 和 .exe。
      local cmd = dir and fs.joinpath(dir, "node_modules", ".bin", name) or name
      local path = vim.fn.exepath(cmd)
      if path ~= "" and (not accept or accept(path)) then return path, name, dir end
    end
    if not dir then return end
    local parent = fs.dirname(dir)
    -- 到达仓库或文件系统根目录后，最后查一次 PATH。
    dir = parent ~= dir and not vim.uv.fs_stat(fs.joinpath(dir, ".git")) and parent or nil
  end
end

-- Conform 需要保留缺失的命令名，以便报告工具不可用。
function M.command(buf, name)
  local path, _, dir = find(fs.dirname(vim.api.nvim_buf_get_name(buf)), { name })
  return dir and path or name
end

-- 上游预设可能优先匹配外层的 package.json。工作区不能越过更近的仓库根目录。
function M.root(buf, name)
  local markers = vim.lsp.config[name].root_markers
  local repo = fs.root(buf, ".git")
  local root = markers and fs.root(buf, markers)
  if repo and (not root or not fs.relpath(repo, root)) then return repo end
  return root or fs.dirname(vim.api.nvim_buf_get_name(buf))
end

-- 仅 TypeScript 7 起支持 --lsp。替换命令后重新探测；包装脚本本身可能不变，
-- 所以不支持的结果只短暂复用，避免打开多个文件时反复启动旧版 tsc。
local supported = {}
local function supports_lsp(path)
  local stat = vim.uv.fs_stat(path)
  if not stat then return false end
  local stamp = { stat.ino, stat.size, stat.mtime.sec, stat.mtime.nsec }
  local cached = supported[path]
  if
    cached
    and vim.deep_equal(cached.stamp, stamp)
    and (cached.ok or vim.uv.now() < cached.retry)
  then
    return cached.ok
  end
  local ok, proc = pcall(vim.system, { path, "--version" }, { text = true })
  local result = ok and proc:wait(2000)
  local version = result and result.code == 0 and vim.version.parse(result.stdout or "")
  local valid = version and version.major >= 7 or false
  supported[path] = { stamp = stamp, ok = valid, retry = vim.uv.now() + 2000 }
  return valid
end

-- 同一工作区复用同名服务，从根目录找命令，避免打开文件的顺序决定版本。
function M.server(root, name, spec)
  if name == "tsc" then
    local path = find(root, { "tsc", "tsgo" }, supports_lsp)
    if path then return { path, "--lsp", "--stdio" } end
    return
  end
  if name == "oxlint" then
    local path, cmd = find(root, { "oxlint", "vp" })
    if cmd == "vp" then return { path, "lint", "--lsp" } end
    if path then return { path, "--lsp" } end
    return
  end
  local path = find(root, { spec.cmd or spec.package or name })
  if path then return { path, name == "biome" and "lsp-proxy" or "--stdio" } end
end

return M
