-- 原生补全菜单。沿用命令行的圆角和文件栏的图标。
local icons = require "plugins.icons"
local M = {}

-- 左侧显示类型图标，名称和附加说明依次排在后面。
vim.opt.completeitemalign = { "kind", "abbr", "menu" }
-- 插入模式和命令行共用补全菜单边框。
vim.opt.pumborder = vim.o.winborder
-- 给右侧文档留出空间，限制长签名和候选列表占用的屏幕范围。
vim.opt.pumheight = 10
vim.opt.pummaxwidth = 60

-- 复用 mini.icons 的类型配色。颜色候选保留 Neovim 自带的真实色块。
---@param item lsp.CompletionItem
function M.item(item)
  local kind = vim.lsp.protocol.CompletionItemKind[item.kind]
  if not kind or kind == "Color" then return {} end
  local icon, group = icons.get("lsp", kind)
  return { kind = icon .. " ", kind_hlgroup = group }
end

return M
