-- 远程代码链接。按键时才读取 Git 信息，链接格式复用 Snacks 的平台规则。
local map = require "lib.map"

local function warn(message) vim.notify(message, vim.log.levels.WARN) end

-- 文件可以位于当前工作目录之外，只查询本地仓库。
local function git(root, ...)
  local result = vim.system({ "git", "-C", root, ... }, { text = true }):wait()
  if result.code == 0 then return vim.trim(result.stdout) end
end

local function browse(copy)
  if vim.fn.executable "git" == 0 then return warn "Git is required to browse code" end
  local file = vim.api.nvim_buf_get_name(0)
  local root = vim.bo.buftype == "" and file ~= "" and vim.fs.root(0, ".git")
  local path = root and vim.fs.relpath(root, file)
  if not path then return warn "Open a file in a Git repository" end

  -- 一次查询取得提交、文件对象和分支。文件不在 HEAD 中时不生成空链接。
  local refs = git(root, "rev-parse", "HEAD", "HEAD:" .. path, "--abbrev-ref", "HEAD")
  if not refs then return warn "File not found in HEAD" end
  local commit, _, branch = unpack(vim.split(refs, "\n"))

  -- 可视模式下先记录两端的行号，兼容反向选区和矩形选区。
  local a, b = vim.fn.line "v", vim.fn.line "."
  if vim.fn.mode() ~= "n" then vim.cmd.normal { args = { vim.keycode "<Esc>" }, bang = true } end
  local fields = {
    file = vim.uri.encode(path),
    branch = vim.uri.encode(branch),
    commit = commit,
    line_start = math.min(a, b),
    line_end = math.max(a, b),
  }

  -- 多个远端时只列名称，避免把认证信息带到菜单或剪贴板里。
  local function use(remote)
    if not remote then return end
    local raw = git(root, "remote", "get-url", remote)
    if not raw then return warn "Cannot read Git remote" end
    local gitbrowse = require("plugins.snacks").gitbrowse
    local repo = gitbrowse.get_repo((raw:gsub("^(https?://)[^/]*@", "%1")))
    local what = (copy or branch == "HEAD") and "permalink" or "file"
    local url = gitbrowse.get_url(repo, fields, { what = what })
    if url == repo then return warn "Unsupported Git remote" end
    if copy then
      vim.fn.setreg("+", url)
      vim.notify "Copied Git permalink"
    else
      local _, err = vim.ui.open(url)
      if err then warn(err) end
    end
  end

  local remotes = vim.split(git(root, "remote") or "", "\n", { trimempty = true })
  if #remotes == 0 then return warn "No Git remotes found" end
  if #remotes == 1 then return use(remotes[1]) end
  vim.ui.select(remotes, { prompt = "Select Git remote" }, use)
end

-- 浏览当前分支的代码，分离 HEAD 时直接打开当前提交。
map({ "n", "x" }, "<leader>go", function() browse(false) end, "Open code in browser")
-- 分享时固定到当前提交，避免分支更新后行号偏移。
map({ "n", "x" }, "<leader>gy", function() browse(true) end, "Copy Git permalink")
