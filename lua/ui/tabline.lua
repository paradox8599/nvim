-- 顶部文件栏：只显示 Tab 和 Shift-Tab 能切换到的缓冲区。

local icons = require "plugins.icons"
local M = {}

-- 左键点击图标或文件名，与键盘切换一样在当前窗口打开文件。
function M.select(buf, _, button)
  if button == "l" and vim.fn.buflisted(buf) == 1 then vim.api.nvim_set_current_buf(buf) end
end

-- 按缓冲区列表顺序取名。同名文件带上父目录，仍重名时用缓冲区编号区分。
local function files()
  local items, counts = {}, {}
  local current = vim.api.nvim_get_current_buf()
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
  local items, active, counts = files()
  -- 多个标签页时，右侧显示当前页和总页数。
  local pages = vim.fn.tabpagenr "$"
  local page = pages > 1 and (" %d/%d "):format(vim.fn.tabpagenr(), pages) or ""
  if #items == 0 then return "%=" .. page end

  -- 预留左右两个箭头。显示到列表首尾时，相应的箭头就可以省掉。
  local room = vim.o.columns - #page - 2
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

    -- 只给图标叠加前景色，保留当前标签的背景；文件名中的百分号按字面显示。
    local hl = item.buf == vim.api.nvim_get_current_buf() and "%#TabLineSel#" or "%#TabLine#"
    local click = "%" .. item.buf .. "@v:lua.require'ui.tabline'.select@"
    local glyph = " %#(%$" .. color .. "$" .. icon .. "%#)"
    labels[i] = hl .. click .. glyph .. text:gsub("%%", "%%%%") .. "%T"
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
  return left .. table.concat(labels, "", first, last) .. "%#TabLineFill#" .. right .. "%=" .. page
end

-- 只打开一个文件时也保留顶部这一行，避免正文上下移动。
vim.opt.showtabline = 2
-- 交给 Neovim 在重绘顶部栏时生成内容。
vim.opt.tabline = "%!v:lua.require'ui.tabline'.render()"

return M
