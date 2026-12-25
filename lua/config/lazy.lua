-- 插件单独存放，避免 :Lazy clean 清理同一 NVIM_APPNAME 下的 AstroNvim 插件。
local fn, uv = vim.fn, vim.uv
local root = fn.stdpath "data" .. "/lazy-native"
local path = root .. "/lazy.nvim"
local url = "https://github.com/folke/lazy.nvim.git"
local lockfile = fn.stdpath "config" .. "/lazy-lock.json"

local function git(dir, ...)
  local cmd = { "git", "-C", dir, ... }
  local env = fn.environ()
  env.GIT_DIR, env.GIT_WORK_TREE, env.GIT_INDEX_FILE = nil, nil, nil
  env.GIT_TERMINAL_PROMPT = "0"
  local result = vim.system(cmd, { text = true, env = env, clear_env = true }):wait(120000)
  if result.code ~= 0 then error(result.stderr or "Git failed", 0) end
end

-- 管理器本身也跟随锁文件。先在临时目录检出完整版本，中断不会留下半个 lazy.nvim。
local function bootstrap(commit)
  if not uv.fs_stat(path) then
    fn.mkdir(root, "p")
    local tmp = assert(uv.fs_mkdtemp(root .. ".XXXXXX"))
    local ok, err = pcall(function()
      git(tmp, "clone", "--filter=blob:none", "--no-checkout", url, ".")
      git(tmp, "checkout", "--detach", commit)
      assert(uv.fs_rename(tmp, path))
    end)
    if not ok then
      fn.delete(tmp, "rf")
      error(err, 0)
    end
  elseif fn.readfile(path .. "/.git/HEAD", "", 1)[1] ~= commit then
    git(path, "fetch", "origin", commit)
    git(path, "checkout", "--detach", commit)
  end
  vim.opt.rtp:prepend(path)
end

-- Lazy 的安装和恢复都会按本机版本重写整个锁。启动时只改副本，手动更新才写入仓库。
local function sync(lazy, targets, missing, changed)
  local options = require("lazy.core.config").options
  local lock = require "lazy.manage.lock"
  lock.load()
  local tmp = fn.tempname()
  options.lockfile = tmp
  local ok, err = pcall(function()
    local function run(action, names)
      if #names == 0 then return end
      -- 同时新增插件、调整已有版本时，第二步仍须使用仓库原来的目标。
      lock.lock = vim.deepcopy(targets)
      action { plugins = names, wait = true, lockfile = true, clear = false }
    end
    run(lazy.install, missing)
    run(lazy.restore, changed)
  end)
  options.lockfile, lock.lock = lockfile, targets
  fn.delete(tmp)
  if not ok then error(err, 0) end
end

local function setup()
  local targets = vim.json.decode(table.concat(fn.readfile(lockfile), "\n"))
  for name, entry in pairs(targets) do
    local sha = entry.commit
    assert(type(sha) == "string" and #sha == 40 and sha:match "^%x+$", "Invalid lock: " .. name)
  end
  bootstrap(assert(targets["lazy.nvim"], "Missing lazy.nvim in lazy-lock.json").commit)

  local lazy = require "lazy"
  lazy.setup {
    root = root,
    -- 关闭独立的全屏遮罩，避免它也继承浮窗边框。
    ui = { border = vim.o.winborder, backdrop = 100 },
    spec = require "config.plugins",
    -- 等锁定版本就绪后再加载任何编辑插件。
    defaults = { lazy = true },
    install = { missing = false },
    checker = { enabled = false },
    change_detection = { enabled = false },
    local_spec = false,
    pkg = { enabled = false },
    rocks = { enabled = false, root = root .. "-rocks" },
    readme = { enabled = false },
    concurrency = 4,
    -- Gitsigns 和 Markdown 需要先配置再挂载首个文件；TODO 只用高亮和 Snacks 搜索。
    performance = { rtp = { disabled_plugins = { "gitsigns", "render-markdown", "todo" } } },
  }

  -- 直接读 Git 引用，版本一致时不启动 Git 进程，也不访问远端。
  local repo = require "lazy.manage.git"
  local function matches(plugin)
    local info = repo.info(plugin.dir)
    return info and info.commit == targets[plugin.name].commit
  end
  local missing, changed = {}, {}
  for _, plugin in ipairs(lazy.plugins()) do
    local name = plugin.name
    assert(targets[name], name .. " is not locked. Run :Lazy install to add new plugins.")
    if not plugin._.installed then
      table.insert(missing, name)
    elseif
      not uv.fs_stat(plugin.dir .. "/.git/index")
      and vim.deep_equal(fn.readdir(plugin.dir), { ".git" })
    then
      -- 只有 .git 且尚未检出时，HEAD 也可能已经指向目标版本。
      assert(repo.get_origin(plugin.dir) == plugin.url, "Check plugin origin: " .. plugin.dir)
      git(plugin.dir, "checkout", "--detach", targets[name].commit)
    elseif not matches(plugin) then
      -- Lazy 会重装来源不同的插件。自动同步时保留用户手动替换的仓库。
      assert(repo.get_origin(plugin.dir) == plugin.url, "Check plugin origin: " .. plugin.dir)
      table.insert(changed, name)
    end
  end
  if #missing + #changed > 0 then
    sync(lazy, targets, missing, changed)
    local failed = {}
    for _, plugin in ipairs(lazy.plugins()) do
      if not matches(plugin) or require("lazy.core.plugin").has_errors(plugin) then
        table.insert(failed, plugin.name)
      end
    end
    assert(#failed == 0, "Check :Lazy and restart to retry: " .. table.concat(failed, ", "))
  end

  -- 这两个插件通过入口脚本注册按键和文件类型，其余插件按首次 require 加载。
  lazy.load { plugins = { "nvim-surround", "nvim-treesitter" } }
end

local ok, err = pcall(setup)
if not ok then vim.notify("Plugin setup failed: " .. tostring(err), vim.log.levels.ERROR) end
return ok
