-- 使用实际的 Snacks 浮窗、Yazi 和 ImageMagick，仅替换无头环境缺少的图形终端。
local api, fn = vim.api, vim.fn
local root, dir = fn.getcwd(), fn.tempname()
vim.opt.rtp:prepend(fn.stdpath "data" .. "/lazy-native/snacks.nvim")
vim.opt.rtp:prepend(root)
vim.g.mapleader = " "
require "integrations.terminal"
require "integrations.yazi" -- 在临时更改 XDG_CONFIG_HOME 前确定预览器路径。
assert(fn.mkdir(dir) == 1)
vim.env.XDG_CONFIG_HOME, vim.env.APPDATA, vim.env.YAZI_CONFIG_HOME = dir, dir, nil
vim.o.columns, vim.o.lines = 120, 40

local current
vim.ui.img._supported = function() return true end
vim.ui.img.set = function(png, rect)
  assert(not current and png:sub(1, 8) == "\137PNG\r\n\26\n")
  assert(rect.col > vim.o.columns / 2 and rect.col + rect.width <= vim.o.columns)
  assert(rect.row > 0 and rect.row + rect.height <= vim.o.lines)
  current = png
  return 1
end
vim.ui.img.del = function(id)
  if id == math.huge then return end -- VimLeavePre 清理全部图片。
  assert(id == 1 and current)
  current = nil
end
local function wait(condition) assert(vim.wait(4000, condition, 20), "Yazi preview timed out") end

local function run()
  assert(vim.uv.fs_copyfile("docs/assets/code.png", dir .. "/1.png"))
  assert(vim.uv.fs_copyfile("docs/assets/markdown.png", dir .. "/2 图 [a].png"))
  assert(fn.writefile({ "text" }, dir .. "/3.txt") == 0)

  -- 文件在仓库里，Space tw 应从临时工作目录打开。
  vim.cmd.edit "init.lua"
  vim.cmd.cd(dir)
  vim.cmd.normal " tw"
  local buf = api.nvim_get_current_buf()
  local job = vim.b[buf].terminal_job_id
  local path = vim.b[buf].snacks_terminal.env.NVIM_YAZI_PREVIEW
  wait(function() return current ~= nil end)
  local first = current
  api.nvim_chan_send(job, "j")
  wait(function() return current and current ~= first end)
  local second = current
  vim.cmd.normal " tw"
  wait(function() return not current end)
  vim.cmd.normal " tw"
  wait(function() return current == second end)
  assert(api.nvim_get_current_buf() == buf)
  api.nvim_chan_send(job, "j")
  wait(function() return not current end)
  api.nvim_chan_send(job, "kkj")
  wait(function() return current == second end)
  api.nvim_chan_send(job, "q")
  wait(function() return not current and not vim.uv.fs_stat(path) end)

  -- 交换两个目录，Space tW 应从文件所在的临时目录打开。
  vim.cmd.edit "3.txt"
  vim.cmd.cd(root)
  vim.cmd.normal " tW"
  wait(function() return current ~= nil end)
  api.nvim_chan_send(vim.b.terminal_job_id, "q")
  wait(function() return not current end)
  assert(fn.getcwd(0) == root)
end

local ok, err = xpcall(run, debug.traceback)
vim.cmd.cd(root)
assert(fn.delete(dir, "rf") == 0)
assert(ok, err)
print "yazi: OK"
