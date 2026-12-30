-- 通用编辑选项。具体文件的缩进等设置仍可由文件类型规则和 .editorconfig 覆盖。

-- 显示行号。配合相对行号，光标所在行仍显示实际行号。
vim.opt.number = true
-- 其他行显示距光标的行数，方便用 3j、5k 等命令跳转。
vim.opt.relativenumber = true
-- 启用光标所在行的高亮，颜色跟随当前主题。
vim.opt.cursorline = true
-- 只突出当前行号，保留正文原有的背景色。
vim.opt.cursorlineopt = "number"
-- 固定预留标记列，避免诊断标记出现或消失时正文左右移动。
vim.opt.signcolumn = "yes"
-- 所有分屏共用底部一条状态栏，显示当前窗口的信息。
vim.opt.laststatus = 3
-- 诊断、悬浮文档等原生浮窗的默认边框，插件窗口也沿用此样式。
vim.opt.winborder = "rounded"
-- 滚动时尽量在光标上下各保留 8 个屏幕行，便于阅读上下文。
vim.opt.scrolloff = 8

-- :split 在当前窗口下方打开新窗口。
vim.opt.splitbelow = true
-- :vsplit 在当前窗口右侧打开新窗口。
vim.opt.splitright = true

-- 沿用默认的自动折行，优先在空格或标点处折行，不向文件插入换行符。
vim.opt.linebreak = true
-- 折行后的续行与原行缩进对齐。
vim.opt.breakindent = true

-- 默认检查英文并忽略中日韩文字。文件类型和项目仍可单独指定拼写语言。
if vim.o.spelllang == "en" then vim.opt.spelllang = { "en", "cjk" } end

-- 显示下方指定的空白字符，普通的行内空格仍留白。
vim.opt.list = true
-- 用 » 标出 Tab 的起点，· 标出行尾空格，␣ 标出不换行空格。
vim.opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }
-- 文件末尾下方留白，隐藏默认的 ~ 占位符。
vim.opt.fillchars:append { eob = " " }

-- 搜索时默认忽略大小写，例如 /user 也能找到 User。
vim.opt.ignorecase = true
-- 手动输入的搜索模式包含大写字母时区分大小写，例如 /User 不匹配 user。
vim.opt.smartcase = true

-- 按 Tab 缩进时插入空格，文件中已有的 Tab 不会被自动改写。
vim.opt.expandtab = true
-- 每 2 列设置一个制表位，决定 Tab 字符显示时会前进到哪一列。
vim.opt.tabstop = 2
-- 取 0 让自动缩进和 >>、<< 的步长跟随 tabstop，默认每级 2 列。
vim.opt.shiftwidth = 0
-- Markdown 沿用全局缩进，关闭内置插件的 4 空格默认值。
vim.g.markdown_recommended_style = 0

-- 把撤销历史写入本机状态目录，重新打开文件后仍可用 u 撤销。
vim.opt.undofile = true
-- 因未保存的修改而无法退出时，提示选择保存、放弃或取消；:q! 仍直接放弃。
vim.opt.confirm = true
