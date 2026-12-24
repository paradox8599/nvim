-- Dial 的增减和切换规则。首次使用时由 require 加载，后续按键复用同一份配置。

-- 将插件加入运行路径并加载操作命令。
vim.pack.add { "https://github.com/monaqa/dial.nvim" }

local augend = require "dial.augend"
local rules = require("dial.config").augends

-- Dial 给负数补零时会把零放到负号前；只修正本地规则，让 -02 加一得到 -01。
local decimal = augend.integer.new { natural = false }
function decimal:add(text, step)
  local result = augend.integer.alias.decimal_int:add(text, step)
  result.text = result.text:gsub("^(0+)%-", "-%1")
  return result
end

-- 光标所在位置优先，没有匹配时继续向行尾查找。
rules:register_group {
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

-- 先在当前行找标记，再核对 Markdown 语法，排除代码注释、链接等同形文本。
local function marker(pattern, kind, rule)
  return augend.user.new {
    find = function(line, cursor)
      -- 点号重复会沿用上次的规则，可能已经切到其他文件。
      if vim.bo.filetype ~= "markdown" then return end
      local first, last = line:find(pattern)
      if not first or last < (cursor or 1) then return end

      -- 只检查 Markdown 主语法树。Dial 和 Tree-sitter 的字节列分别从 1 和 0 开始。
      local row = vim.fn.line "." - 1
      local tree = vim.treesitter.get_parser(0, "markdown"):parse()[1]
      local node = tree:root():named_descendant_for_range(row, first - 1, row, last)
      if node and node:type():match(kind) then return { from = first, to = last } end
    end,
    add = function(text, step) return rule:add(text, step) end,
  }
end

-- 两个方向都切换任务状态，同时识别大写的 [X]。
local checkbox = augend.constant.new { elements = { "[ ]", "[x]" }, preserve_case = true }

-- 仅扩展 Markdown，保留数字、日期等默认规则，光标所在的内容仍然优先。
rules:on_filetype {
  markdown = vim.list_extend({
    -- Ctrl-a 增加一个 #，Ctrl-x 减少一个，限制在一至六级。
    marker("#+", "^atx_h[1-6]_marker$", augend.misc.alias.markdown_header),
    marker("%[[ xX]%]", "^task_list_marker_", checkbox),
  }, rules:get "default"),
}

-- 交给 Dial 处理次数和点号重复。
return require "dial.map"
