-- 原生诊断样式。行尾摘要和展开详情共用淡色背景，标记列只取前景色。
local color = require "lib.color"
local severity = vim.diagnostic.severity

-- 从主题的错误、类型、函数和字符高亮取色，与文件栏的图标保持一致。
local sources = { Error = "ErrorMsg", Warn = "Type", Info = "Function", Hint = "Character" }

-- 仅在启动和切换主题时计算。透明背景不强加底色，缺少主题色时沿用原生诊断色。
local function colors()
  local function get(name) return vim.api.nvim_get_hl(0, { name = name, link = false }) end
  local normal = get "Normal"
  for name, source in pairs(sources) do
    local accent = get(source).fg or get("Diagnostic" .. name).fg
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

-- 按严重程度区分错误、警告、信息和提示，使用与文件栏相同的 Nerd Font。
return {
  [severity.ERROR] = "󰅚",
  [severity.WARN] = "󰀪",
  [severity.INFO] = "󰋽",
  [severity.HINT] = "󰌶",
}
