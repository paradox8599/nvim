-- 固定使用官方 Catppuccin Mocha，显式指定深色背景以关闭终端明暗自动检测。
vim.o.background = "dark"

-- 自动探测也会调用 vim.pack.get，可能把旧插件目录重新写成锁文件。
require("catppuccin").setup {
  auto_integrations = false,
  integrations = {
    gitsigns = true,
    grug_far = true,
    mason = true,
    mini = { enabled = true },
    neotree = true,
    nvim_surround = true,
    render_markdown = true,
    snacks = true,
    which_key = true,
  },
}
vim.cmd.colorscheme "catppuccin-mocha"
