-- 各功能共用的 Snacks 入口。首次 require 时加载。

-- 限定在 2.x，仅由调用方启用需要的组件。
vim.pack.add {
  { src = "https://github.com/folke/snacks.nvim", version = vim.version.range "2.x" },
}

local snacks = require "snacks"

-- Words 在首次加载时读取配置。光标停留 100 毫秒后请求引用高亮。
snacks.config.words = { debounce = 100 }

return snacks
