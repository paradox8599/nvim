-- 文本编辑插件和快捷键。具体版本由 vim.pack 的锁文件记录。

local map = require "lib.map"

vim.pack.add {
  -- ys 添加、cs 替换、ds 删除成对符号；选中后按 S 包裹选区，按 R 仍可整行替换。
  {
    src = "https://github.com/kylechui/nvim-surround",
    version = vim.version.range "4.x",
  },
}

-- 普通模式下首次按 Ctrl-a 或 Ctrl-x 时加载 Dial，可视模式保留原生批量编号。
local function dial(direction) require("plugins.dial").manipulate(direction, "normal") end

-- Ctrl-a 增加数值或向前切换，支持 5 Ctrl-a 等次数前缀。
map("n", "<C-a>", function() dial "increment" end, "Increment or cycle forward")
-- Ctrl-x 减少数值或反向切换。
map("n", "<C-x>", function() dial "decrement" end, "Decrement or cycle backward")
