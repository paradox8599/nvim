-- 用 Snacks 显示缩进层级，突出光标所在的代码块。

local snacks = require "plugins.snacks"
snacks.config.indent = {
  -- 用细竖线标记每级缩进。
  indent = { char = "▏" },
  -- 高亮当前作用域的竖线，不给代码加下划线。
  scope = { enabled = true, char = "▏", underline = false },
  -- 高亮从上向下展开，每步 20 毫秒，总时长最多 120 毫秒。
  animate = { enabled = true, style = "down", duration = { step = 20, total = 120 } },
}
snacks.indent.enable()
