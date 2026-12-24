-- 通用快捷键。Neovim 定义映射时就会展开前缀，因此先设置两个 Leader。

local map = require "lib.map"

-- 通用快捷键以空格开头。
vim.g.mapleader = " "
-- 缓冲区或文件类型专用的快捷键以逗号开头。
vim.g.maplocalleader = ","

-- 普通模式下用 Esc 清除搜索高亮和多光标、刷新差异并重绘屏幕。
-- 直接复制原生 Ctrl-L 映射，避免之后按 Esc 触发 Herdr 的向右切窗。
map("n", "<Esc>", vim.fn.maparg("<C-l>", "n"), "Clear search and multicursors, refresh diffs")

-- 普通和可视模式下用 Ctrl-S 按需保存整个文件，插入模式保留原生的函数签名提示。
map({ "n", "x" }, "<C-s>", "<Cmd>update<CR>", "Save if changed")

-- Space q 关闭当前窗口；关闭最后一个窗口时退出 Neovim。
map("n", "<leader>q", "<Cmd>confirm quit<CR>", "Quit window")
-- Space Q 退出所有窗口，遇到未保存的修改时先询问。
map("n", "<leader>Q", "<Cmd>confirm qall<CR>", "Quit Neovim")

-- 普通模式下 Ctrl-q 和 Space q 一样关闭当前窗口。矩形选择仍可用 Ctrl-v。
map("n", "<C-q>", "<Cmd>confirm quit<CR>", "Quit window")

-- 单按 j/k 逐屏幕行移动；带次数时按实际行移动，仍能对照相对行号。
-- 只改普通和可视模式，dj、dk 等操作仍以整行为单位。
for key, direction in pairs { j = "Down", k = "Up" } do
  local screen = "g" .. key
  map(
    { "n", "x" },
    key,
    function() return vim.v.count == 0 and screen or key end,
    direction .. " by screen line (count: text lines)",
    { expr = true }
  )
  -- gj/gk 直接移动到下一行或上一行，跳过当前行内的折行。
  map({ "n", "x" }, screen, key, direction .. " by text line")
end

-- 普通模式下 J 合并行后光标留在原处，支持 3J 等次数前缀，不占用书签。
map("n", "J", function()
  local cursor = vim.api.nvim_win_get_cursor(0)
  vim.cmd.normal { args = { vim.v.count1 .. "J" }, bang = true }
  vim.api.nvim_win_set_cursor(0, cursor)
end, "Join lines and keep cursor position")

-- 用原生 qa、qb 等录制，q 停止。@ 回放最近录制的宏，3@ 连续回放三次。
map("n", "@", function()
  local reg = vim.fn.reg_recorded()
  if reg == "" then return end
  vim.cmd.normal { args = { vim.v.count1 .. "@" .. reg }, bang = true }
end, "Replay last recorded macro")

-- Space @ 保留原生回放入口：Space @a 指定宏，Space @@ 重复上次回放。
map("n", "<leader>@", "@", "Replay specified macro")

-- Space Space u 按需加载并开关内置撤销树，按 j/k 切换正文版本。
map("n", "<leader><leader>u", "<Cmd>packadd nvim.undotree<CR><Cmd>Undotree<CR>", "Toggle undo tree")

-- 复制到系统剪贴板：普通模式下用 Space yy 复制整行，选中后用 Space y 复制选区。
map({ "n", "x" }, "<leader>y", '"+y', "Yank to system clipboard")

-- 从系统剪贴板粘贴：普通模式下粘贴到光标后或下一行，可视模式下替换选区。
map({ "n", "x" }, "<leader>p", '"+p', "Paste from system clipboard")
