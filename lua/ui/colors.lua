-- 主题选择。只记住本机选择的主题，深浅色仍由终端决定。
local M = {}

-- 官方插件也提供同名的 catppuccin。放在内置主题之后，用带款式的名称选中官方版。
vim.pack.add({ { src = "https://github.com/catppuccin/nvim", name = "catppuccin" } }, {
  load = function(plugin) vim.opt.runtimepath:append(plugin.path) end,
})

-- 只注册运行时路径，选中或预览时才加载配色。
vim.pack.add({
  { src = "https://github.com/folke/tokyonight.nvim", version = vim.version.range "4.x" },
  "https://github.com/Mofiqul/vscode.nvim",
  { src = "https://github.com/AstroNvim/astrotheme", version = vim.version.range "4.x" },
}, { load = false })

-- 用深色方案名标识主题。内置 Catppuccin 和 VS Code 的深浅配色各自共用一个入口。
local themes = {
  {
    id = "catppuccin",
    dark = "Catppuccin Mocha · Built-in",
    light = "Catppuccin Latte · Built-in",
  },
  {
    id = "catppuccin-mocha",
    day = "catppuccin-latte",
    dark = "Catppuccin Mocha · Official",
    light = "Catppuccin Latte · Official",
  },
  {
    id = "tokyonight-night",
    day = "tokyonight-day",
    dark = "Tokyo Night · Night",
    light = "Tokyo Night · Day",
  },
  { id = "vscode", dark = "VS Code Dark", light = "VS Code Light" },
  { id = "astrodark", day = "astrolight", dark = "Astrodark", light = "Astrolight" },
}

-- Astrotheme 需要在第一次加载配色之前初始化。
vim.api.nvim_create_autocmd("ColorSchemePre", {
  pattern = "astro*",
  once = true,
  callback = function() require("astrotheme").setup {} end,
})

-- 如果首次打开时就是浅色，回到深色时也使用 Night，避免插件回落到 Moon。
vim.api.nvim_create_autocmd("ColorSchemePre", {
  pattern = "tokyonight-day",
  once = true,
  callback = function() require("tokyonight").styles.dark = "night" end,
})

-- 先应用主题微调，补全、图标和状态栏再从调整后的高亮取色。
vim.api.nvim_create_autocmd("ColorScheme", { callback = require "ui.theme_highlights" })

local function scheme(theme) return vim.o.background == "light" and theme.day or theme.id end

-- 只接受列表中的主题。首次启动或已保存的选择失效时使用内置 Catppuccin。
local path = vim.fs.joinpath(vim.fn.stdpath "state", "theme")
local function restore()
  local saved = vim.fn.filereadable(path) == 1 and vim.fn.readfile(path, "", 1)[1]
  for _, theme in ipairs(themes) do
    if theme.id == saved then return theme end
  end
  return themes[1]
end

-- 当前配色相同时跳过加载，避免打开菜单时重绘。
local function apply(theme)
  local name = scheme(theme)
  if name ~= vim.g.colors_name then vim.cmd.colorscheme(name) end
end
apply(restore())

-- 把当前主题放在第一项，打开菜单时保持原有配色。预览只影响当前进程。
function M.pick()
  local id = vim.g.colors_name or "default"
  local original = { id = id }
  local truecolor = vim.o.termguicolors
  local choices = {}
  for _, theme in ipairs(themes) do
    if theme.id == id or theme.day == id then
      original = theme
      table.insert(choices, 1, theme)
    else
      table.insert(choices, theme)
    end
  end

  -- 确认可能早于最后一次预览，关闭时以最终选择为准；取消则恢复原主题。
  local function preview(theme)
    theme = theme or original
    -- 第三方主题会主动开启真彩色，回到原主题时还原终端设置。
    if theme.id == original.id and vim.o.termguicolors ~= truecolor then
      vim.o.termguicolors = truecolor
    end
    apply(theme)
  end
  vim.ui.select(choices, {
    prompt = "Theme",
    format_item = function(theme) return theme[vim.o.background] end,
    snacks = {
      -- 缩小选择框，直接在原窗口看效果。输入筛选时也可以按一次 Esc 取消。
      layout = { layout = { width = 36, min_width = 0 } },
      win = { input = { keys = { ["<Esc>"] = { "cancel", mode = { "i", "n" } } } } },
      on_change = function(_, item) preview(item and item.item) end,
    },
  }, function(theme)
    preview(theme)
    if theme then vim.fn.writefile({ theme.id }, path) end
  end)
end

return M
