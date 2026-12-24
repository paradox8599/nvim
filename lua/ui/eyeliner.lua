-- 行内字符查找提示。跳过插件入口的常亮设置，只在等待目标字符时显示。
local map = require "lib.map"
vim.pack.add({ "https://github.com/jinh0/eyeliner.nvim" }, { load = false })

local eyeliner = require "eyeliner"
eyeliner.setup {
  -- 按下查找键才计算候选字符，调暗查找方向上的其他文字。
  highlight_on_key = true,
  dim = true,
  -- 统一定义全局快捷键，避免插件在切换窗口时覆盖文件树等局部映射。
  default_keymaps = false,
}

-- 未命中或 t/T 停在原处时不会触发插件依赖的 CursorMoved，等原生查找结束后清理。
local ns = vim.api.nvim_create_namespace "eyeliner"
local function highlight(forward)
  local buf = vim.api.nvim_get_current_buf()
  eyeliner.highlight { forward = forward }
  vim.schedule(function()
    if vim.api.nvim_buf_is_loaded(buf) then vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
  end)
end

-- 只添加提示，移动、次数和操作符仍交给原生 f/F/t/T。
for key, desc in pairs {
  f = "Find character forward",
  F = "Find character backward",
  t = "Move before next character",
  T = "Move after previous character",
} do
  map({ "n", "x", "o" }, key, function()
    if vim.bo.buftype == "" then highlight(key == "f" or key == "t") end
    return key
  end, desc, { expr = true })
end
