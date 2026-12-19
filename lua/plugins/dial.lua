-- Dial 的增减和切换规则。首次使用时由 require 加载，后续按键复用同一份配置。

-- 将插件加入运行路径并加载操作命令。
vim.pack.add { "https://github.com/monaqa/dial.nvim" }

local augend = require "dial.augend"

-- Dial 给负数补零时会把零放到负号前；只修正本地规则，让 -02 加一得到 -01。
local decimal = augend.integer.new { natural = false }
function decimal:add(text, step)
  local result = augend.integer.alias.decimal_int:add(text, step)
  result.text = result.text:gsub("^(0+)%-", "-%1")
  return result
end

-- 光标所在位置优先，没有匹配时继续向行尾查找。
require("dial.config").augends:register_group {
  default = {
    -- 保留二进制、十六进制和带符号的十进制整数，兼容大小写前缀。
    augend.integer.alias.binary,
    augend.integer.new { radix = 2, prefix = "0B" },
    augend.integer.alias.hex,
    augend.integer.new { radix = 16, prefix = "0X", case = "upper" },
    decimal,

    -- 切换布尔值、逻辑运算符和相等判断，符号两侧无需空格。
    augend.constant.alias.bool,
    augend.constant.new { elements = { "True", "False" } },
    augend.constant.new { elements = { "and", "or" } },
    augend.constant.new { elements = { "&&", "||" }, word = false },
    augend.constant.new { elements = { "===", "!==" }, word = false },
    augend.constant.new { elements = { "==", "!=" }, word = false },

    -- 按光标所在字段调整版本号和日期，日期支持年在前或日在前。
    augend.semver.alias.semver,
    augend.date.alias["%Y/%m/%d"],
    augend.date.alias["%Y-%m-%d"],
    augend.date.alias["%d/%m/%Y"],
    -- Dial 没有内置的日-月-年规则，显式定义以免把连字符当成负号。
    augend.date.new { pattern = "%d-%m-%Y", default_kind = "day", only_valid = true },
  },
}

-- 交给 Dial 处理次数和点号重复。
return require "dial.map"
