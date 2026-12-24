-- 全局状态栏：左侧显示彩色模式标签，文件、诊断和位置信息沿用 Neovim 默认值。

-- 用不同的主题色区分模式，按字符、行和矩形选择时分别显示选区类型。
local modes = {
  n = { "NORMAL", "Function" },
  i = { "INSERT", "String" },
  v = { "VISUAL", "Keyword" },
  V = { "V-LINE", "Keyword" },
  ["\22"] = { "V-BLOCK", "Keyword" },
  s = { "SELECT", "Special" },
  R = { "REPLACE", "ErrorMsg" },
  c = { "COMMAND", "Type" },
  r = { "PROMPT", "Type" },
  t = { "TERM", "Number" },
  ["!"] = { "SHELL", "Number" },
}

-- 预先生成带配色的标签；%* 让后面的文件信息恢复原生状态栏配色。
local labels = {}
local function update_labels()
  local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
  for key, mode in pairs(modes) do
    local text, source = unpack(mode)
    local group = "Mode" .. text:gsub("-", "")
    local color = vim.api.nvim_get_hl(0, { name = source, link = false })
    vim.api.nvim_set_hl(0, group, {
      fg = normal.bg,
      bg = color.fg,
      ctermfg = normal.ctermbg,
      ctermbg = color.ctermfg,
      bold = true,
    })
    labels[key] = "%#" .. group .. "# " .. text .. " %* "
  end
  labels.S, labels["\19"] = labels.s, labels.s
end

-- 初次加载和切换主题时更新颜色，日常重绘只查表。
update_labels()
vim.api.nvim_create_autocmd("ColorScheme", { callback = update_labels })

-- 关闭命令行里重复的模式提示。
vim.opt.showmode = false
-- 在默认状态栏左侧显示模式标签。
vim.opt.statusline:prepend "%{%v:lua.require'ui.statusline'.mode()%}"

-- 文件名与右侧信息之间显示章节路径。限制宽度，长路径优先保留最内层标题。
vim.o.statusline = vim.o.statusline:gsub(
  "%%=",
  function() return "%.36{v:lua.require'ui.statusline'.section()}%=" end,
  1
)

return {
  mode = function() return labels[vim.fn.mode()] or labels.n end,
  -- 窄终端、特殊缓冲区和关闭了语法树的大文件不展示章节。
  section = function()
    if
      vim.bo.filetype ~= "markdown"
      or vim.o.columns < 80
      or vim.bo.buftype ~= ""
      or not vim.b.ts_highlight
    then
      return ""
    end
    return require("languages.markdown_headings").path()
  end,
}
