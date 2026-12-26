-- 固定使用官方 Catppuccin Mocha，显式指定深色背景以关闭终端明暗自动检测。
vim.o.background = "dark"

-- 自动探测也会调用 vim.pack.get，可能把旧插件目录重新写成锁文件。
require("catppuccin").setup {
  auto_integrations = false,
  -- 补全菜单的普通项、选中项和命中字符使用一致的背景。
  custom_highlights = function(c)
    return {
      Pmenu = { fg = c.text, bg = c.mantle },
      PmenuBorder = { fg = c.overlay0, bg = c.mantle },
      PmenuSel = { fg = c.text, bg = c.surface0, bold = true },
      PmenuExtra = { fg = c.overlay2, bg = c.mantle },
      PmenuExtraSel = { fg = c.text, bg = c.surface0, style = {} },
      PmenuMatch = { fg = c.blue, bg = c.mantle, bold = true },
      PmenuMatchSel = { fg = c.blue, bg = c.surface0, bold = true },
    }
  end,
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

-- 混色和终端色映射共用 Mocha 的 RGB 数值。
local palette = require("catppuccin.palettes").get_palette "mocha"
return vim.tbl_map(function(hex) return tonumber(hex:sub(2), 16) end, palette)
