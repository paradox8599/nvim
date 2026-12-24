-- 原生诊断显示。行尾显示摘要，停留时展开详情，保留默认下划线。
local icons = require "ui.diagnostics"

-- 停留 300 毫秒后触发 CursorHold；此选项也控制空闲时写入交换文件的时机。
vim.opt.updatetime = 300

vim.diagnostic.config {
  -- 左侧标记和行尾摘要使用相同的图标。
  signs = { text = icons },
  -- 行尾只显示消息的第一行，展开详情时隐藏该行摘要，避免重复。
  virtual_text = {
    current_line = false,
    spacing = 2,
    -- 色块两端各留一格。
    prefix = function(diagnostic) return " " .. icons[diagnostic.severity] end,
    suffix = " ",
    format = function(diagnostic) return diagnostic.message:match "[^\r\n]+" end,
  },
  -- 当前行下方显示全部诊断，长消息自动换行，移到其他行时收起。
  virtual_lines = { current_line = true, overflow = "wrap" },
}
