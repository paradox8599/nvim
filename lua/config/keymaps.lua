-- 通用快捷键。Neovim 定义映射时就会展开前缀，因此先设置两个 Leader。

local map = require "lib.map"

-- 通用快捷键以空格开头。
vim.g.mapleader = " "
-- 缓冲区或文件类型专用的快捷键以逗号开头。
vim.g.maplocalleader = ","

-- 普通模式下用 Esc 清除搜索高亮和多光标、刷新差异并重绘屏幕。
-- 直接复制原生 Ctrl-L 映射，避免之后按 Esc 触发 Herdr 的向右切窗。
map("n", "<Esc>", vim.fn.maparg("<C-l>", "n"), "Clear search and multicursors, refresh diffs")

-- 复制到系统剪贴板：普通模式下用 Space yy 复制整行，选中后用 Space y 复制选区。
map({ "n", "x" }, "<leader>y", '"+y', "Yank to system clipboard")

-- 从系统剪贴板粘贴：普通模式下粘贴到光标后或下一行，可视模式下替换选区。
map({ "n", "x" }, "<leader>p", '"+p', "Paste from system clipboard")
