-- 固定使用官方 Catppuccin Mocha，显式指定深色背景以关闭终端明暗自动检测。
vim.o.background = "dark"

-- 用独立的插件名安装，按款式加载，避免与 Neovim 内置的 catppuccin 混淆。
vim.pack.add { { src = "https://github.com/catppuccin/nvim", name = "catppuccin" } }
vim.cmd.colorscheme "catppuccin-mocha"
