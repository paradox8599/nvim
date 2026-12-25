-- 原生诊断样式。行尾摘要和展开详情共用淡色背景，标记列只取前景色。
local color = require "lib.color"
local severity = vim.diagnostic.severity

-- 标记列、行尾摘要和状态栏共用同一套级别、顺序、图标和主题取色来源。
local levels = {
  { sev = severity.ERROR, name = "Error", source = "ErrorMsg", icon = "󰅚" },
  { sev = severity.WARN, name = "Warn", source = "Type", icon = "󰀪" },
  { sev = severity.INFO, name = "Info", source = "Function", icon = "󰋽" },
  { sev = severity.HINT, name = "Hint", source = "Character", icon = "󰌶" },
}
local icons = {}
for _, item in ipairs(levels) do
  icons[item.sev] = item.icon
end

-- 仅在启动和切换主题时计算。透明背景不强加底色，缺少主题色时沿用原生诊断色。
local function colors()
  local function get(name) return vim.api.nvim_get_hl(0, { name = name, link = false }) end
  local normal = get "Normal"
  for _, item in ipairs(levels) do
    local name = item.name
    local accent = get(item.source).fg or get("Diagnostic" .. name).fg
    if accent then
      -- 底色混入 15% 主题色。浅色模式下加深文字和图标，避免黄色警告对比度过低。
      local bg = normal.bg and color.mix(normal.bg, accent, 0.15)
      local fg = vim.o.background == "light" and color.mix(accent, 0, 0.4) or accent
      local ctermfg = color.terminal(fg)
      vim.api.nvim_set_hl(0, "DiagnosticVirtualText" .. name, {
        fg = fg,
        bg = bg,
        ctermfg = ctermfg,
        ctermbg = bg and color.terminal(bg),
      })
      vim.api.nvim_set_hl(0, "DiagnosticSign" .. name, { fg = fg, ctermfg = ctermfg })
      vim.api.nvim_set_hl(0, "DiagnosticVirtualLines" .. name, {
        link = "DiagnosticVirtualText" .. name,
      })
    end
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
