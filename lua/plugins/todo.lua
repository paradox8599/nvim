-- 首次编辑或搜索时启用待办注释，先加载 Snacks 以便插件注册搜索源。
require "plugins.snacks"

-- 仅使用高亮和 Snacks 搜索，跳过依赖其他后端的命令。
vim.pack.add({
  { src = "https://github.com/folke/todo-comments.nvim", version = vim.version.range "1.x" },
}, { load = false })

require("todo-comments").setup {
  -- 保留正文高亮，左侧标记栏留给诊断和 Git。
  signs = false,
}
