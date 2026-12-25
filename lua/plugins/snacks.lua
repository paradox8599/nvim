-- 各功能共用的 Snacks 入口。首次 require 时加载。

local snacks = require "snacks"

-- Picker 的最小尺寸不含边框，小窗口里给四条边各留一格。
local function fit(layout)
  local box = layout.layout
  box.min_width = math.min(box.min_width, vim.o.columns - 2)
  box.min_height = math.min(box.min_height, vim.o.lines - 2)
end
snacks.config.picker = { layouts = { vertical = { config = fit }, select = { config = fit } } }

-- 状态栏上方从下往上排列，按文字宽度收缩。长消息只露出第一行。
snacks.config.notifier = {
  style = "minimal",
  top_down = false,
  padding = false,
  width = { min = 1, max = 0.7 },
  height = { min = 1, max = 1 },
  -- 结果保留两秒，进度动画每秒刷新十次。
  timeout = 2000,
  refresh = 100,
  icons = { info = " 󰋽", warn = " ", error = " ✗" },
}
-- 淡化背景，不参与窗口切换，不遮住按键菜单。
snacks.config.style("notification", { focusable = false, zindex = 60, wo = { winblend = 25 } })

-- Words 在首次加载时读取配置。光标停留 100 毫秒后请求引用高亮。
snacks.config.words = { debounce = 100 }

return snacks
