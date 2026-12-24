-- Markdown 阅读和编辑选项。沿用内置文件类型规则，大文件和源码模式也生效。

-- 保留软换行，按窗口宽度折行，避免中英混排时在空格处提前折行。
vim.opt_local.linebreak = false
-- 按内置列表规则识别编号和项目符号，让折行后的正文与首行正文对齐。
vim.opt_local.breakindentopt:append "list:-1"
-- J 合并两行中文时不额外插入空格，中英文之间保留原来的空格规则。
vim.opt_local.formatoptions:append "B"

-- o 在列表和引用下续写，其他位置保留原生行为。
local map = require "lib.map"
map(
  "n",
  "o",
  require("languages.markdown_list").below,
  "Continue Markdown list or open line below",
  { buf = 0, expr = true }
)

-- 普通模式回车跟随链接。保留 gx、gf、gF 和插入模式的回车行为。
map("n", "<CR>", require "languages.markdown_link", "Follow Markdown link or move down", 0)

-- 切换文件类型时恢复窗口选项与按键，formatoptions 已由内置 Markdown 插件恢复。
vim.b.undo_ftplugin = (vim.b.undo_ftplugin or "")
  .. "\nsetlocal linebreak< breakindentopt<"
  .. "\nsilent! nunmap <buffer> o"
  .. "\nsilent! nunmap <buffer> <CR>"
