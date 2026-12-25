-- 界面共用的图标和配色，按文件名或文件类型查找。

-- 只安装 mini.icons，版本限定在 0.19 系列。
vim.pack.add {
  { src = "https://github.com/nvim-mini/mini.icons", version = vim.version.range "0.19" },
}

-- 使用 Nerd Font 图标，查询结果由插件缓存。
local icons = require "mini.icons"
icons.setup()

-- 沿用 Mocha 的语法配色，让文件图标和补全菜单保持一致。
local function match_theme()
  local colors = {
    Blue = "Label",
    Cyan = "Character",
    Green = "String",
    Grey = "Comment",
    Orange = "Number",
    Purple = "Keyword",
    Red = "ErrorMsg",
    Yellow = "Type",
  }
  for color, group in pairs(colors) do
    vim.api.nvim_set_hl(0, "MiniIcons" .. color, { link = group })
  end
end

-- 初次加载和重新应用配色时关联图标颜色。
match_theme()
vim.api.nvim_create_autocmd("ColorScheme", { callback = match_theme })

return icons
