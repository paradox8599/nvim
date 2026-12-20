-- 顶部栏：左侧与 Neo-tree 对齐，编辑区只显示 Tab 和 Shift-Tab 能切换到的文件。

local icons = require "plugins.icons"
local M = {}

-- 聚焦侧栏时，让文件标签继续指向上一个编辑窗口。
local function editor()
  if vim.bo.filetype ~= "neo-tree" then return vim.api.nvim_get_current_win() end
  local prev = vim.fn.win_getid(vim.fn.winnr "#")
  if prev ~= 0 and vim.bo[vim.api.nvim_win_get_buf(prev)].filetype ~= "neo-tree" then
    return prev
  end
  return vim.fn.win_getid(2)
end

-- 左键点击图标或文件名，在编辑区打开文件，保留侧栏。
function M.select(buf, _, button)
  if button ~= "l" or vim.fn.buflisted(buf) ~= 1 then return end
  local win = editor()
  if win == 0 then return end
  vim.api.nvim_set_current_win(win)
  vim.api.nvim_set_current_buf(buf)
end

-- 复用 Neo-tree 的高亮和点击动作。按侧栏实际宽度补齐三个标签均分后的余数。
local function sidebar()
  local win = vim.fn.win_getid(1)
  if vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= "neo-tree" then return "", 0 end
  local state = require("neo-tree.sources.manager").get_state_for_window(win)
  if not state or state.current_position ~= "left" then return "", 0 end
  local width = vim.api.nvim_win_get_width(win)
  -- 至少需要三个标签字符和四个分隔字符，否则只留空位。
  local selector = (" "):rep(width)
  if width >= 7 then
    local tabs = require("neo-tree.ui.selector").get_selector(state, width)
    selector = "%-" .. width .. "(" .. tabs .. "%T%)"
  end
  -- 让超长文件名从分隔线之后开始截断，不挤占侧栏。
  return selector .. "%#WinSeparator#│%#TabLineFill#%<", width + 1
end

-- 按缓冲区列表顺序取名。同名文件带上父目录，仍重名时用缓冲区编号区分。
local function files(current)
  local items, counts = {}, {}
  local active = 1
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.fn.buflisted(buf) == 1 then
      local path = vim.api.nvim_buf_get_name(buf)
      local name = path == "" and "[No Name]" or vim.fs.basename(path)
      local longer = path:match "[^/]+/[^/]+$" or name
      counts[name] = (counts[name] or 0) + 1
      if longer ~= name then counts[longer] = (counts[longer] or 0) + 1 end
      items[#items + 1] = { buf = buf, name = name, longer = longer }
      if buf == current then active = #items end
    end
  end

  return items, active, counts
end

-- 从当前文件向两侧填充，只为可见区域附近的文件计算宽度和修改标记。
function M.render()
  local prefix, offset = sidebar()
  local current = vim.api.nvim_win_get_buf(editor())
  local items, active, counts = files(current)
  -- 多个标签页时，右侧显示当前页和总页数。
  local pages = vim.fn.tabpagenr "$"
  local page = pages > 1 and (" %d/%d "):format(vim.fn.tabpagenr(), pages) or ""
  if #items == 0 then return prefix .. "%=" .. page end

  -- 预留左右两个箭头。显示到列表首尾时，相应的箭头就可以省掉。
  local room = vim.o.columns - offset - #page - 2
  local labels = {}
  local function include(i)
    local item = items[i]
    local name = counts[item.name] > 1 and item.longer or item.name
    if counts[name] > 1 then name = item.buf .. ":" .. name end
    -- 用原文件名查图标，按实际显示宽度为图标和空格预留位置。
    local icon, color = icons.get("file", item.name)
    local text = " " .. vim.fn.strtrans(name) .. (vim.bo[item.buf].modified and " + " or " ")
    local width = vim.api.nvim_strwidth(" " .. icon .. text)
    if i == 1 then width = width - 1 end
    if i == #items then width = width - 1 end
    if i ~= active and width > room then return false end
    room = room - width

    -- 只有当前文件的图标使用彩色，其他图标沿用标签文字的颜色。
    local selected = item.buf == current
    local hl = selected and "%#TabLineSel#" or "%#TabLine#"
    if selected then icon = "%#(%$" .. color .. "$" .. icon .. "%#)" end
    -- 图标和文件名都可点击，文件名中的百分号按字面显示。
    local click = "%" .. item.buf .. "@v:lua.require'ui.tabline'.select@"
    labels[i] = hl .. click .. " " .. icon .. text:gsub("%%", "%%%%") .. "%T"
    return true
  end

  local first, last = active, active
  include(active)
  while first > 1 and include(first - 1) do
    first = first - 1
  end
  while last < #items and include(last + 1) do
    last = last + 1
  end
  local left = first > 1 and "‹" or ""
  local right = last < #items and "›" or ""
  local tabs = table.concat(labels, "", first, last)
  return prefix .. left .. tabs .. "%#TabLineFill#" .. right .. "%=" .. page
end

-- 拖动分隔线时同步调整顶部选择器的宽度。
vim.api.nvim_create_autocmd("WinResized", { command = "redrawtabline" })

-- 只打开一个文件时也保留顶部这一行，避免正文上下移动。
vim.opt.showtabline = 2
-- 交给 Neovim 在重绘顶部栏时生成内容。
vim.opt.tabline = "%!v:lua.require'ui.tabline'.render()"

return M
