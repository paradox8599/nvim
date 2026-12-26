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

-- npm 和 Mason 的符号链接指向 typescript/bin/tsc。只读对应包的信息，
-- 包装脚本（包括 Windows .cmd）仍查询它实际运行的版本。
local function probe(path, manifest)
  if manifest then
    local ok, version = pcall(function()
      local pkg = vim.json.decode(table.concat(vim.fn.readfile(manifest), "\n"))
      if pkg.name == "typescript" then return vim.version.parse(pkg.version) end
    end)
    if ok and version then return version.major >= 7 end
  end

  local opts = { text = true, timeout = 2000 }
  local ok, result = vim.async.pawait(
    function(done) return vim.system({ path, "--version" }, opts, vim.schedule_wrap(done)) end
  )
  if ok and result.code == 124 then return nil, "Version check timed out: " .. path end
  local version = ok and result.code == 0 and vim.version.parse(result.stdout or "")
  if not version then return nil, "Could not determine TypeScript version: " .. path end
  return version.major >= 7
end

-- 同一命令的并发检查共用一个任务。包装脚本未变时，旧版或失败结果仍允许稍后重试。
local probes = {}
local function supports_lsp(path)
  local real = vim.uv.fs_realpath(path)
  if not real then return false end
  local manifest = real:match "[/\\]typescript[/\\]bin[/\\]tsc$"
    and fs.joinpath(fs.dirname(fs.dirname(real)), "package.json")
  local stat = manifest and vim.uv.fs_stat(manifest)
  if not stat or stat.type ~= "file" or stat.size > 256 * 1024 then
    manifest, stat = nil, vim.uv.fs_stat(real)
  end
  if not stat then return false end
  local stamp = { real, stat.ino, stat.size, stat.mtime.sec, stat.mtime.nsec }
  local entry = probes[path]
  if
    not entry
    or not vim.deep_equal(entry.stamp, stamp)
    or (entry.retry and vim.uv.now() >= entry.retry)
  then
    entry = { stamp = stamp, task = vim.async.run(probe, path, manifest):detach() }
    probes[path] = entry
  end
  local valid, err = vim.async.await(entry.task)
  if not valid and not entry.retry then entry.retry = vim.uv.now() + 2000 end
  return valid, err
end

-- 与其他项目命令使用相同的查找顺序。探测失败仍可用后面的候选，但不能据此判定缺包。
function M.typescript(buf, root, done)
  local file = vim.api.nvim_buf_get_name(buf)
  vim.async.run(function()
    local failure
    local path = find(root, { "tsc", "tsgo" }, function(candidate)
      local valid, err = supports_lsp(candidate)
      failure = failure or err
      return valid
    end)
    -- 探测期间可能改名、关闭或切换预设。安装和启动都只处理仍适用的结果。
    if not vim.api.nvim_buf_is_loaded(buf) or vim.api.nvim_buf_get_name(buf) ~= file then return end
    local tools = vim.b[buf].language_tools
    if not tools or tools.server ~= "tsc" or tools.root ~= root then return end
    if path then return done { path, "--lsp", "--stdio" } end
    done(nil, failure)
  end)
end

-- 同一工作区复用同名服务，从根目录找命令，避免打开文件的顺序决定版本。
function M.server(root, name, spec)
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
