-- 原生补全菜单。沿用命令行的圆角和文件栏的图标，随主题切换配色。
local icons = require "plugins.icons"
local M = {}

-- 左侧显示类型图标，名称和附加说明依次排在后面。
vim.opt.completeitemalign = { "kind", "abbr", "menu" }
-- 插入模式和命令行共用补全菜单边框。
vim.opt.pumborder = "rounded"
-- 给右侧文档留出空间，限制长签名和候选列表占用的屏幕范围。
vim.opt.pumheight = 10
vim.opt.pummaxwidth = 60

-- 使用主题的正文色、注释色和函数色，保留菜单自己的背景。
local function colors()
  local function get(name) return vim.api.nvim_get_hl(0, { name = name, link = false }) end
  local normal, muted, accent = get "Normal", get "Comment", get "Function"
  local menu, selected = get "Pmenu", get "PmenuSel"
  local function paint(name, fg, bg, bold)
    vim.api.nvim_set_hl(0, name, {
      fg = fg.fg,
      ctermfg = fg.ctermfg,
      bg = bg.bg,
      ctermbg = bg.ctermbg,
      bold = bold,
    })
  end
  -- 浮窗复用 Pmenu 时先保留其原色，避免补全菜单的调整影响其他浮窗。
  if vim.api.nvim_get_hl(0, { name = "NormalFloat" }).link == "Pmenu" then
    paint("NormalFloat", menu, menu)
  end
  -- Astrotheme 的文件树选中行复用 PmenuSel。只保留底色，让图标和 Git 状态沿用各自的颜色。
  if vim.api.nvim_get_hl(0, { name = "NeoTreeCursorLine", create = false }).link == "PmenuSel" then
    vim.api.nvim_set_hl(0, "NeoTreeCursorLine", { bg = selected.bg, ctermbg = selected.ctermbg })
  end
  paint("Pmenu", normal, menu)
  paint("PmenuBorder", get "NonText", menu)
  paint("PmenuSel", normal, selected, true)
  paint("PmenuExtra", muted, menu)
  paint("PmenuExtraSel", normal, selected)
  paint("PmenuMatch", accent, menu, true)
  paint("PmenuMatchSel", accent, selected, true)
end
colors()
vim.api.nvim_create_autocmd("ColorScheme", { callback = colors })

-- 复用 mini.icons 的类型配色。颜色候选保留 Neovim 自带的真实色块。
---@param item lsp.CompletionItem
function M.item(item)
  local kind = vim.lsp.protocol.CompletionItemKind[item.kind]
  if not kind or kind == "Color" then return {} end
  local icon, group = icons.get("lsp", kind)
  return { kind = icon .. " ", kind_hlgroup = group }
end

return M
