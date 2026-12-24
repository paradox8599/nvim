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
local link = require "languages.markdown_link"
map("n", "<CR>", link.open, "Follow Markdown link or move down", 0)
-- 选中文字后，用剪贴板中的网页地址创建链接。
map("x", "<leader>ml", link.wrap, "Link selection to clipboard URL", 0)
-- 仅对光标下的本地图片打开预览，q 或 Esc 关闭浮窗。
map("n", "<leader>mi", link.preview, "Preview local image", 0)
-- 将剪贴板截图保存到文档旁的 assets/，插入相对路径。
map(
  "n",
  "<leader>mp",
  function() require "languages.markdown_paste"() end,
  "Paste clipboard image",
  0
)
-- 手动检查相对路径、标题锚点和引用式链接，结果并入原生诊断。
map("n", "<leader>mc", function() require "languages.markdown_check"() end, "Check local links", 0)

-- 切换文件类型时恢复窗口选项与按键，formatoptions 已由内置 Markdown 插件恢复。
vim.b.undo_ftplugin = (vim.b.undo_ftplugin or "")
  .. "\nsetlocal linebreak< breakindentopt<"
  .. "\nsilent! nunmap <buffer> o"
  .. "\nsilent! nunmap <buffer> <CR>"
  .. "\nsilent! xunmap <buffer> <leader>ml"
  .. "\nsilent! nunmap <buffer> <leader>mi"
  .. "\nsilent! nunmap <buffer> <leader>mp"
  .. "\nsilent! nunmap <buffer> <leader>mc"

-- ih/ah 选择章节，ic/ac 选择代码块。i 只选内容，a 包含标题或围栏。
for key, desc in pairs {
  ih = "Section body",
  ah = "Entire section",
  ic = "Code block contents",
  ac = "Entire code block",
} do
  map(
    { "x", "o" },
    key,
    function() return require("languages.markdown_objects").motion(key) end,
    desc,
    { buf = 0, expr = true }
  )
  vim.b.undo_ftplugin = vim.b.undo_ftplugin
    .. "\nsilent! xunmap <buffer> "
    .. key
    .. "\nsilent! ounmap <buffer> "
    .. key
end
