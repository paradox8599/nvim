-- 插入模式自动配对。沿用原来的括号平衡、对称空格、成对删除和跨引号跳转。

local autopairs = require "ultimate-autopair"
local large = require "lib.large"
local enabled = true
autopairs.init {
  autopairs.extend_default {
    -- 命令行和搜索保持原生输入。
    cmap = false,
    -- Markdown 的链接和任务框通常在同一行，避免逐个检查其他行的括号。
    multiline = function() return vim.bo.filetype ~= "markdown" end,
    extensions = {
      -- 跳过特殊缓冲区和 Tree-sitter 能识别的注释。
      cond = {
        cond = function(fn)
          return enabled
            and vim.bo.buftype == ""
            and not fn.in_node { "comment", "line_comment", "block_comment" }
        end,
      },
      -- 输入外层右括号时，允许越过中间的闭合引号。
      fly = { nofilter = true },
    },
    config_internal_pairs = {
      { '"', '"', fly = true },
      { "'", "'", fly = true },
    },
  },
  -- 回车先取消补全候选并换行，再按括号规则展开，最后尝试 Markdown 续写。
  {
    profile = "raw",
    {
      p = 20,
      check = function(input)
        if input.key == "\r" and vim.fn.pumvisible() == 1 then return vim.keycode "<C-e><CR>" end
        -- 比默认配对规则先执行。大文件直接输入原键，避免插件重新解析整份语法树。
        if large(0) then return input.key end
      end,
    },
    -- 仅在行尾续写，行中回车保留普通的拆行行为。
    {
      p = 5,
      check = function(input)
        if input.key == "\r" and input.col > #input.line and vim.bo.filetype == "markdown" then
          return vim.keycode "<Cmd>lua require('languages.markdown_list').newline()<CR>"
        end
      end,
    },
  },
}

-- 只停用配对规则，保留上面单独定义的补全和 Markdown 回车行为。
return function()
  enabled = not enabled
  vim.notify("Automatic pairs: " .. (enabled and "on" or "off"))
end
