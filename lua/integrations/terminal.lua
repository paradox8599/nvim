-- 终端工具。按键时才检查命令并启动进程，同一工作目录下复用隐藏的浮窗。
local map = require "lib.map"

-- 直接执行程序，不依赖特定的 shell。
local function toggle(cmd, dir)
  if vim.fn.executable(cmd) == 0 then
    return vim.notify(cmd .. " not found in PATH", vim.log.levels.WARN)
  end
  local terminal = require("plugins.snacks").terminal
  if cmd == "yazi" then return require("integrations.yazi").toggle(terminal, dir) end
  terminal.toggle { cmd }
end

-- 从窗口工作目录或当前文件所在目录启动 Yazi。
map("n", "<leader>tw", function() toggle "yazi" end, "Toggle Yazi (working directory)")
map("n", "<leader>tW", function()
  local dir = vim.fn.expand "%:p:h"
  if vim.bo.buftype ~= "" or vim.fn.isdirectory(dir) == 0 then dir = nil end
  toggle("yazi", dir)
end, "Toggle Yazi (file directory)")
-- 用 Lazydocker 查看和管理 Docker 容器。
map("n", "<leader>td", function() toggle "lazydocker" end, "Toggle Lazydocker")
-- 用 bottom 查看进程和系统资源占用。
map("n", "<leader>tb", function() toggle "btm" end, "Toggle bottom (btm)")
