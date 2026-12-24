-- LSP 编辑操作。沿用原生 grn 和 gra，旧快捷键调用同一套内置功能。
local map = require "lib.map"

-- 重命名光标下的符号及其引用。
map("n", "<leader>lr", function() vim.lsp.buf.rename() end, "Rename symbol")

-- 请求光标位置或选区可用的修复和重构操作。
map({ "n", "x" }, "<leader>la", function() vim.lsp.buf.code_action() end, "Show code actions")

-- 大写 A 只请求文件级操作，如整理导入；不附带当前行诊断，也不自动执行。
local function source_actions()
  vim.lsp.buf.code_action { context = { only = { "source" }, diagnostics = {} } }
end
for _, key in ipairs { "grA", "<leader>lA" } do
  map("n", key, source_actions, "Show file-wide code actions")
end
