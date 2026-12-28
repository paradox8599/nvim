-- Herdr 面板导航。Herdr 负责把按键转发给 Neovim，这里负责决定何时切出编辑器。

local map = require "lib.map"
local pane = vim.env.HERDR_PANE_ID
local in_herdr = pane and pane ~= ""

local function focus_pane(direction)
  -- 优先使用当前 Herdr 会话提供的程序路径，未指定时再从 PATH 查找。
  local bin = vim.env.HERDR_BIN_PATH
  if not bin or bin == "" then bin = "herdr" end
  if vim.fn.executable(bin) == 0 then return false end

  -- 没有相邻面板时命令也会成功，需检查焦点是否真的移动。
  local cmd = { bin, "pane", "focus", "--pane", pane, "--direction", direction }
  local result = vim.system(cmd, { timeout = 300 }):wait()
  if result.code ~= 0 then return false end
  local ok, data = pcall(vim.json.decode, result.stdout)
  return ok and vim.tbl_get(data, "result", "focus", "changed") == true
end

local directions = { h = "left", j = "down", k = "up", l = "right" }
for key, direction in pairs(directions) do
  local lhs = "<C-" .. key .. ">"

  -- 普通模式先切 Neovim 分屏，到边界再切 Herdr 面板。
  map("n", lhs, function()
    local before = vim.api.nvim_get_current_win()
    vim.cmd.wincmd(key)
    if in_herdr and vim.api.nvim_get_current_win() == before then focus_pane(direction) end
  end, "Focus " .. direction)

  -- 浮动终端直接切面板，保持终端输入模式。未切换时把原键交给终端程序。
  if in_herdr then
    map("t", lhs, function()
      if vim.api.nvim_win_get_config(0).relative ~= "" and focus_pane(direction) then return "" end
      return lhs
    end, "Focus Herdr pane " .. direction, { expr = true })
  end
end
