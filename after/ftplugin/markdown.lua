-- Markdown 阅读和编辑选项。沿用内置文件类型规则，大文件和源码模式也生效。

-- 保留软换行，按窗口宽度折行，避免中英混排时在空格处提前折行。
vim.opt_local.linebreak = false
-- 按内置列表规则识别编号和项目符号，让折行后的正文与首行正文对齐。
vim.opt_local.breakindentopt:append "list:-1"
-- J 合并两行中文时不额外插入空格，中英文之间保留原来的空格规则。
vim.opt_local.formatoptions:append "B"

-- 局部按键只注册一次。切换文件类型时同步撤销，避免遗留 Markdown 映射。
local map = require "lib.map"
vim.b.undo_ftplugin = (vim.b.undo_ftplugin or "") .. "\nsetlocal linebreak< breakindentopt<"
local function bind(modes, lhs, rhs, desc, expr)
  for mode in modes:gmatch "." do
    map(mode, lhs, rhs, desc, { buf = 0, expr = expr })
    vim.b.undo_ftplugin = vim.b.undo_ftplugin .. ("\nsilent! %sunmap <buffer> %s"):format(mode, lhs)
  end
end

-- o 在列表和引用下续写，其他位置保留原生行为。
bind(
  "n",
  "o",
  require("languages.markdown_list").below,
  "Continue Markdown list or open line below",
  true
)
-- 普通模式回车跟随链接。保留 gx、gf、gF 和插入模式的回车行为。
local link = require "languages.markdown_link"
bind("n", "<CR>", link.open, "Follow Markdown link or move down")
-- 输入本地链接时补全路径和标题，正文仍然使用单词补全。
if vim.bo.buftype == "" then require "languages.markdown_completion"() end
-- 可视模式下应用行内样式，或用剪贴板地址创建链接。
local style = require "languages.markdown_selection"
bind("x", "<leader>mb", function() style "**" end, "Bold")
bind("x", "<leader>mi", function() style "*" end, "Italic")
bind("x", "<leader>ms", function() style "~~" end, "Strikethrough")
bind("x", "<leader>mc", function() style "`" end, "Inline code")
bind("x", "<leader>ml", function() style "link" end, "Link selection to clipboard URL")
-- 仅对光标下的本地图片打开预览，q 或 Esc 关闭浮窗。
bind("n", "<leader>mi", link.preview, "Preview local image")
-- 将剪贴板截图保存到文档旁的 assets/，插入相对路径。
bind(
  "n",
  "<leader>mp",
  function() require "languages.markdown_paste"() end,
  "Paste clipboard image"
)
-- 手动检查相对路径、标题锚点和引用式链接，结果并入原生诊断。
bind("n", "<leader>mc", function() require "languages.markdown_check"() end, "Check local links")
-- 列出指向文档或当前章节的链接，回车跳到引用位置。
bind("n", "<leader>mb", function() link.backlinks(false) end, "Find document backlinks")
bind("n", "<leader>mB", function() link.backlinks(true) end, "Find section backlinks")

-- 左右调整整节标题层级，普通模式下生效；可视模式 ml 仍然创建链接。
bind(
  "n",
  "<leader>mh",
  function() require("languages.markdown_headings").shift(-1) end,
  "Promote section"
)
bind(
  "n",
  "<leader>ml",
  function() require("languages.markdown_headings").shift(1) end,
  "Demote section"
)
-- 章节整体上下移动，保留子标题层级。
bind(
  "n",
  "<leader>mj",
  function() require("languages.markdown_headings").move(1) end,
  "Move section down"
)
bind(
  "n",
  "<leader>mk",
  function() require("languages.markdown_headings").move(-1) end,
  "Move section up"
)

-- 重命名时核对项目内的 Markdown 引用，未引用的图片只提供预览。
bind(
  "n",
  "<leader>mr",
  function() require("languages.markdown_assets").rename() end,
  "Rename image and update links"
)
bind(
  "n",
  "<leader>mu",
  function() require("languages.markdown_assets").unused() end,
  "Find unreferenced images"
)

-- 小写 t 搜索当前文档，大写 T 搜索整个项目，包含未保存的任务。
bind("n", "<leader>mt", function() require "languages.markdown_tasks"(false) end, "Find open tasks")
bind(
  "n",
  "<leader>mT",
  function() require "languages.markdown_tasks"(true) end,
  "Find open tasks in project"
)

-- 仅手动统计正文，避免编辑时重复扫描长文档。
bind(
  "n",
  "<leader>mw",
  function() require "languages.markdown_stats"() end,
  "Word count and reading time"
)

-- 在当前窗口切换英文拼写检查，忽略中日韩文字和代码块。
bind("n", "<leader>ms", function()
  vim.bo.spelllang = "en,cjk"
  local win = vim.wo[0][0]
  win.spell = not win.spell
  vim.notify("English spell check: " .. (win.spell and "on" or "off"))
end, "Toggle English spell check")
vim.b.undo_ftplugin = vim.b.undo_ftplugin .. "\nsetlocal spell< spelllang<"

-- ih/ah 选择章节，ic/ac 选择代码块。i 只选内容，a 包含标题或围栏。
for key, desc in pairs {
  ih = "Section body",
  ah = "Entire section",
  ic = "Code block contents",
  ac = "Entire code block",
} do
  bind(
    "xo",
    key,
    function() return require("languages.markdown_objects").motion(key) end,
    desc,
    true
  )
end
