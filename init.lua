-- Neovim 启动入口。先加载基础设置，再接入外部工具。

-- 设置窗口、显示、搜索、缩进和文件读写行为。
require "config.options"

-- 在插件注册按键前设置前缀，并在加载插件代码前同步锁定版本。
vim.g.mapleader = " "
vim.g.maplocalleader = ","
if not require "config.lazy" then return end

-- 加载编辑器配色。
require "ui.colors"

-- 用不同底色区分 Git 冲突双方，保留原生编辑按键。
require "ui.conflicts"

-- 启用内置的命令行和消息界面。
require "ui.messages"

-- 普通通知和后台任务共用右下角的单行提示。
require "ui.feedback"

-- 通用输入框和选择菜单居中显示。
require "ui.prompts"

-- 底部状态栏显示模式、文件、Git、诊断和位置信息。
require "ui.statusline"

-- 在操作位置短暂标出复制、粘贴、编辑和搜索结果。
require "ui.operations"

-- 顶部常驻文件栏，按缓冲区切换顺序排列。
require "ui.tabline"

-- 在 Ctrl-L 被重新映射前保存它的原生行为。
require "config.keymaps"

-- 切换和关闭缓冲区，保留当前分屏布局。
require "config.buffers"

-- 对比磁盘版本，处理未保存编辑与外部修改之间的冲突。
require "config.disk"

-- 让 Ctrl-h/j/k/l 在 Neovim 分屏和 Herdr 面板之间移动。
require "integrations.herdr"

-- 编辑插件和快捷键。
require "plugins.editing"
require "config.indent"

-- 根据当前文件和项目配置选择语言服务、检查器和手动格式化工具。
require "languages"

-- 注册 Space f 开头的搜索快捷键，按需加载 Snacks Picker。
require "plugins.search"

-- 当前文件和项目范围的搜索替换。
require "plugins.replace"

-- 注册文件树快捷键，首次打开侧栏时加载 Neo-tree。
require "plugins.tree"

-- 首次打开 Git 仓库中的文件时启用行级改动标记。
require "plugins.gitsigns"

-- 注册 Lazygit 主界面和提交历史快捷键。
require "integrations.lazygit"

-- 在浮动终端中打开文件管理器、容器管理器和系统监视器。
require "integrations.terminal"

-- 在浏览器中查看远程代码，或复制固定到当前提交的链接。
require "integrations.gitbrowse"

-- 按下组合键前缀后，提示当前模式下可用的后续按键。
require "ui.which-key"

-- 只在空启动时显示 NEOVIM 字符画和最近文件。
require "ui.dashboard"

-- 首次打开、新建文件或在空缓冲区输入时加载编辑界面效果，跳过特殊缓冲区。
vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "InsertEnter" }, {
  callback = function(event)
    if vim.bo[event.buf].buftype ~= "" then return end
    -- 缩进引导线和当前作用域动画。
    require "ui.indent"
    -- 高亮代码注释里的 TODO、FIXME 等标记。
    require "plugins.todo"
    -- 远距离跳转时显示光标拖尾。
    require "ui.cursor"
    -- 行内查找时提示可跳转的字符。
    require "ui.char_search"
    -- 当前窗口有可见行超宽时显示行宽参考线。
    require "ui.column"
    -- 界面模块会持续生效，移除这条一次性的自动命令。
    return true
  end,
})
