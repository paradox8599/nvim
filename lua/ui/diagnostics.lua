-- 原生诊断样式。行尾摘要和展开详情共用淡色背景，标记列只取前景色。
local color = require "lib.color"
local severity = vim.diagnostic.severity

-- 诊断文字使用蓝色 Info，状态栏保留主题原有的天蓝色。
local c = require "ui.colors"
local levels = {
  { sev = severity.ERROR, name = "Error", color = c.red, icon = "󰅚" },
  { sev = severity.WARN, name = "Warn", color = c.yellow, icon = "󰀪" },
  { sev = severity.INFO, name = "Info", color = c.blue, status = c.sky, icon = "󰋽" },
  { sev = severity.HINT, name = "Hint", color = c.teal, icon = "󰌶" },
}
local icons = {}
for _, item in ipairs(levels) do
  icons[item.sev] = item.icon
end

local function colors()
  for _, item in ipairs(levels) do
    local text = "DiagnosticVirtualText" .. item.name
    color.set(text, item.color, color.mix(c.base, item.color, 0.15))
    color.set("DiagnosticSign" .. item.name, item.color)
    vim.api.nvim_set_hl(0, "DiagnosticVirtualLines" .. item.name, { link = text })
  end
end
colors()
vim.api.nvim_create_autocmd("ColorScheme", { callback = colors })

-- 摘要只显示消息的第一行，色块两端各留一格。
local summary = {
  spacing = 2,
  prefix = function(diagnostic) return " " .. icons[diagnostic.severity] end,
  suffix = " ",
  format = function(diagnostic) return diagnostic.message:match "[^\r\n]+" end,
}

return {
  levels = levels,
  signs = { text = icons },
  summary = summary,
  other_lines = vim.tbl_extend("force", summary, { current_line = false }),
  details = { current_line = true, overflow = "wrap" },
}
