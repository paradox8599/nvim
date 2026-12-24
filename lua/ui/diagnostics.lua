-- 原生诊断样式。行尾摘要和展开详情共用淡色背景，标记列只取前景色。
local severity = vim.diagnostic.severity

-- 从主题的错误、类型、函数和字符高亮取色，与文件栏的图标保持一致。
local sources = { Error = "ErrorMsg", Warn = "Type", Info = "Function", Hint = "Character" }

-- 按比例混合两个 RGB 颜色。
local function mix(base, tint, amount)
  local result = 0
  for _, unit in ipairs { 65536, 256, 1 } do
    local a = math.floor(base / unit) % 256
    local b = math.floor(tint / unit) % 256
    result = result + math.floor(a + (b - a) * amount + 0.5) * unit
  end
  return result
end

-- 256 色终端用最接近的灰阶表示淡色底，其余颜色映射到 xterm 色立方。
local function terminal(rgb)
  local r, g, b = math.floor(rgb / 65536), math.floor(rgb / 256) % 256, rgb % 256
  if math.max(r, g, b) - math.min(r, g, b) < 32 then
    return 232 + math.max(0, math.min(23, math.floor(((r + g + b) / 3 - 3) / 10)))
  end
  local function level(c) return c < 48 and 0 or math.floor((c - 35) / 40) end
  return 16 + 36 * level(r) + 6 * level(g) + level(b)
end

-- 仅在启动和切换主题时计算。透明背景不强加底色，缺少主题色时沿用原生诊断色。
local function colors()
  local function get(name) return vim.api.nvim_get_hl(0, { name = name, link = false }) end
  local normal = get "Normal"
  for name, source in pairs(sources) do
    local accent = get(source).fg or get("Diagnostic" .. name).fg
    if accent then
      -- 底色混入 15% 主题色。浅色模式下加深文字和图标，避免黄色警告对比度过低。
      local bg = normal.bg and mix(normal.bg, accent, 0.15)
      local fg = vim.o.background == "light" and mix(accent, 0, 0.4) or accent
      local ctermfg = terminal(fg)
      vim.api.nvim_set_hl(0, "DiagnosticVirtualText" .. name, {
        fg = fg,
        bg = bg,
        ctermfg = ctermfg,
        ctermbg = bg and terminal(bg),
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
