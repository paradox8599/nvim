-- Herdr 面板导航。Herdr 负责把按键转发给 Neovim，这里负责决定何时切出编辑器。

local map = require "lib.map"

-- 优先切换 Neovim 分屏，窗口没有变化时再尝试切到相邻的 Herdr 面板。
local function focus(key, direction)
  local before = vim.api.nvim_get_current_win()
  vim.cmd.wincmd(key)
  if vim.api.nvim_get_current_win() ~= before then return end

  -- 在 Herdr 外启动时，只使用 Neovim 自己的分屏导航。
  local pane = vim.env.HERDR_PANE_ID
  if not pane or pane == "" then return end

  -- 优先使用当前 Herdr 会话提供的程序路径，未指定时再从 PATH 查找。
  local bin = vim.env.HERDR_BIN_PATH
  if not bin or bin == "" then bin = "herdr" end
  if vim.fn.executable(bin) == 0 then return end

  -- 从当前面板向指定方向移动，最外侧不环绕。设置 300 毫秒超时，避免长时间等待。
  vim
    .system({ bin, "pane", "focus", "--pane", pane, "--direction", direction }, { timeout = 300 })
    :wait()
end

-- 普通模式下用 Ctrl-h/j/k/l 向左、下、上、右移动焦点。
local directions = { h = "left", j = "down", k = "up", l = "right" }
for key, direction in pairs(directions) do
  map("n", "<C-" .. key .. ">", function() focus(key, direction) end, "Focus " .. direction)
end
