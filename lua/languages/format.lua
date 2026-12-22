-- 按需加载 Conform。项目检测和 :Format 共用它的格式化器定义。
vim.pack.add({ "https://github.com/stevearc/conform.nvim" }, { load = false })
return require "conform"
