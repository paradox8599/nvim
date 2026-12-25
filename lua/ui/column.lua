-- 动态行宽参考线。当前窗口有可见行超宽时整窗显示，不改变换行或格式化设置。
local api = vim.api

-- 复用 Neovim 已读取的 EditorConfig；未指定时沿用 80 列，off 表示不限制。
local function limit()
  local ft = vim.bo.filetype
  if vim.bo.buftype ~= "" or ft == "markdown" or ft == "text" or ft == "help" then return end
  local config = vim.b.editorconfig
  local width = config and config.max_line_length
  if width ~= "off" then return tonumber(width) or 80 end
end

-- 跳过折叠的内容，找到首个超宽行就停止。按显示宽度统计 Tab 和宽字符，不计行内提示。
local function exceeds(width)
  local row, last = vim.fn.line "w0", vim.fn.line "w$"
  while row <= last do
    local folded = vim.fn.foldclosedend(row)
    if folded ~= -1 then
      row = folded + 1
    else
      if vim.fn.strdisplaywidth(vim.fn.getline(row)) > width then return true end
      row = row + 1
    end
  end
  return false
end

-- 只修改当前窗口的局部选项，避免切换文件或分屏时残留。
local function update()
  local width = limit()
  local column = width and width > 0 and exceeds(width) and tostring(width) or ""
  if vim.wo.colorcolumn ~= column then vim.opt_local.colorcolumn = column end
end

api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, {
  callback = function()
    if vim.wo.colorcolumn ~= "" then vim.opt_local.colorcolumn = "" end
  end,
})

-- WinScrolled 也覆盖窗口尺寸变化。等滚动和布局完成再检查，同屏移动光标不重复扫描。
local pending = false
local function refresh()
  if pending then return end
  pending = true
  vim.schedule(function()
    pending = false
    update()
  end)
end
api.nvim_create_autocmd({
  "BufWinEnter",
  "WinEnter",
  "TextChanged",
  "TextChangedI",
  "TextChangedP",
}, { callback = refresh })
api.nvim_create_autocmd("WinScrolled", {
  callback = function()
    if vim.v.event[tostring(api.nvim_get_current_win())] then refresh() end
  end,
})

-- 手动折叠有时不触发滚动。光标停在折叠区域时，再核对一次可见内容。
api.nvim_create_autocmd("CursorHold", {
  callback = function()
    if vim.fn.foldlevel "." > 0 then refresh() end
  end,
})
