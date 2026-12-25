-- 全局状态栏：左侧显示模式和宏录制状态，文件、诊断和位置信息沿用 Neovim 默认值。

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
-- 宏录制提示放在模式标签旁，关闭原生的重复提示。
vim.opt.shortmess:append "q"
local recording = ""
vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
  callback = function(event)
    local reg = event.event == "RecordingEnter" and vim.fn.reg_recording()
    recording = reg and "%#ErrorMsg#● REC @" .. reg .. "%* " or ""
    vim.cmd.redrawstatus()
  end,
})

-- 在默认状态栏左侧显示模式标签。
vim.opt.statusline:prepend "%{%v:lua.require'ui.statusline'.mode()%}"

-- 左侧章节路径优先保留最内层标题，右侧在行列位置等信息前显示搜索计数。
vim.o.statusline = vim.o.statusline:gsub(
  "%%=",
  function()
    return "%.36{v:lua.require'ui.statusline'.section()}%=%{v:lua.require'ui.statusline'.search()}"
  end,
  1
)

local last_buf, last_tick, last_pattern
return {
  mode = function() return (labels[vim.fn.mode()] or labels.n) .. recording end,
  -- 跟随搜索高亮，Esc 清除。编辑时暂停统计，输入新搜索时隐藏上次的结果。
  search = function()
    if vim.v.hlsearch == 0 or vim.bo.buftype ~= "" then return "" end
    if vim.fn.mode():find "^[icR]" then return "" end

    -- n / N 会更新原生计数，但换文件、编辑或新搜索失败时可能仍是旧结果。
    local buf, tick, pattern = vim.api.nvim_get_current_buf(), vim.b.changedtick, vim.fn.getreg "/"
    local refresh = buf ~= last_buf or tick ~= last_tick or pattern ~= last_pattern
    last_buf, last_tick, last_pattern = buf, tick, pattern
    local ok, count = pcall(vim.fn.searchcount, { recompute = refresh, timeout = 10 })
    if not ok or not count.total or count.total == 0 then return "" end
    if count.incomplete == 1 then return "[?/??]" end

    -- 超过 maxsearchcount 后只知道下限，避免把上限当作实际总数。
    local function display(n) return n > count.maxcount and ">" .. count.maxcount or n end
    return ("[%s/%s]"):format(display(count.current), display(count.total))
  end,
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
