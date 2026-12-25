-- 选区内的单行原文替换。固定匹配位置，避免替换后的字符宽度改变矩形选区。
local api, fn = vim.api, vim.fn
local selection = require "lib.selection"

local function input(prompt, callback)
  local keys = { i_esc = { "<Esc>", "cancel", mode = "i" } }
  vim.ui.input({ prompt = prompt, win = { keys = keys } }, function(value)
    if not value then return end
    if value:find "[\r\n]" then return vim.notify("Enter a single line", vim.log.levels.WARN) end
    callback(value)
  end)
end

-- \zs 按 Neovim 的字符边界切分，组合音标跟随基字符。每行只计算一次，ASCII 直接匹配。
local function boundaries(line)
  if not line:find "[\128-\255]" then return end
  local offsets, col = { true }, 1
  for _, char in ipairs(fn.split(line, [[\zs]])) do
    col = col + #char
    offsets[col] = true
  end
  return offsets
end

local function matches(rows, text)
  local found = {}
  for _, row in ipairs(rows) do
    local line = row.line:sub(row.first, row.last)
    local first, last = line:find(text, 1, true)
    local offsets = first and boundaries(line)
    while first do
      local whole = not offsets or (offsets[first] and offsets[last + 1])
      if whole then found[#found + 1] = { row.lnum, row.first + first - 1, #text } end
      first, last = line:find(text, (whole and last or first) + 1, true)
    end
  end
  return found
end

local function confirm(pos, prompt)
  api.nvim_win_set_cursor(0, { pos[1], pos[2] - 1 })
  vim.cmd "normal! zv"
  local id = fn.matchaddpos("IncSearch", { pos }, 100)
  vim.cmd.redraw()
  local choice = fn.confirm(prompt, "&Yes\n&No\n&All\n&Quit\n&Last", 4)
  fn.matchdelete(id)
  return choice
end

local function choose(found, value)
  local prompt = value == "" and "Delete match?" or ("Replace with %s?"):format(fn.strtrans(value))
  local chosen = {}
  for i, pos in ipairs(found) do
    local choice = confirm(pos, prompt)
    if choice == 0 or choice == 4 then break end
    if choice == 3 then return vim.list_extend(chosen, found, i) end
    if choice ~= 2 then chosen[#chosen + 1] = pos end
    if choice == 5 then break end
  end
  return chosen
end

-- 倒序写入，前面的字节位置不变，一次撤销全部。
local function apply(buf, chosen, value)
  for i = #chosen, 1, -1 do
    local pos = chosen[i]
    local row, col = pos[1] - 1, pos[2] - 1
    api.nvim_buf_set_text(buf, row, col, row, col + pos[3], { value })
  end
end

return function()
  local buf = api.nvim_get_current_buf()
  local tick = api.nvim_buf_get_changedtick(buf)
  local function unchanged()
    if api.nvim_get_current_buf() == buf and api.nvim_buf_get_changedtick(buf) == tick then
      return true
    end
    vim.notify("Buffer changed; replacement cancelled", vim.log.levels.WARN)
  end

  local rows = selection.rows()
  selection.leave()
  input("Find in selection", function(text)
    if text == "" or not unchanged() then return end
    local found = matches(rows, text)
    if #found == 0 then return vim.notify "No matches in selection" end
    input("Replace with", function(value)
      if value == text or not unchanged() then return end
      local chosen = choose(found, value)
      if unchanged() then apply(buf, chosen, value) end
    end)
  end)
end
