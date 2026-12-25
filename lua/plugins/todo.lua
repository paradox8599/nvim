-- 首次编辑或搜索时启用待办注释，先加载 Snacks 以便插件注册搜索源。
require "plugins.snacks"

require("todo-comments").setup {
  -- 保留正文高亮，左侧标记栏留给诊断和 Git。
  signs = false,
}
