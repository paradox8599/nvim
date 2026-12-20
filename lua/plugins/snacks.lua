-- 启动页、搜索和缩进线共用的 Snacks 入口。首次 require 时加载，之后复用 Lua 模块缓存。

-- 限定在 2.x，仅由调用方启用需要的组件。
vim.pack.add {
  { src = "https://github.com/folke/snacks.nvim", version = vim.version.range "2.x" },
}

return require "snacks"
