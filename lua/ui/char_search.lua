-- 行内查找提示。每个英文单词或数字串优先提示一次就能跳到的字符。
local api = vim.api
local map = require "lib.map"

-- 按查找方向统计出现次数。光标所在词的剩余部分参与计数，但不单独提示。
local function targets(line, row, col, start, stop, step)
  local counts, first_at, chosen = {}, {}, {}
  -- 仅把 ASCII 字母和数字视为词，标点和下划线用于分词。
  local function in_word(i) return line:find("^[A-Za-z0-9]", i) ~= nil end
  local skip = in_word(col)
  -- 同一词内优先选第一次出现的字符，其次选第二次，第三次及以后不提示。
  local candidate, rank = nil, 3
  local function finish_word()
    if candidate then chosen[line:byte(candidate)] = candidate end
    candidate, rank, skip = nil, 3, false
  end

  for i = start, stop, step do
    if in_word(i) then
      local byte = line:byte(i)
      local count = (counts[byte] or 0) + 1
      counts[byte] = count
      if count == 1 then first_at[byte] = i end
      if not skip and count < rank then
        candidate, rank = i, count
      end
    else
      finish_word()
    end
  end
  finish_word()

  -- 若只能提示第二次出现，同时标出第一次。按字符合并，避免重复绘制同一个落点。
  local first, second = {}, {}
  for byte, pos in pairs(chosen) do
    table.insert(first, { row, first_at[byte] })
    if pos ~= first_at[byte] then table.insert(second, { row, pos }) end
  end
  return first, second
end

local function highlight(forward)
  local line = api.nvim_get_current_line()
  local row, col = vim.fn.line ".", vim.fn.col "."
  if col > #line then return end

  -- 列号从 1 开始，按字节计。向右先跳过光标下的完整字符，超长行只看附近一万字节。
  local start = forward and col + vim.str_utf_end(line, col) + 1 or col - 1
  local stop = forward and math.min(#line, start + 9999) or math.max(1, start - 9999)
  local first, second = targets(line, row, col, start, stop, forward and 1 or -1)
  if #first == 0 then return end

  -- 只在当前窗口调暗查找范围，候选色沿用主题的 Constant 和 Define。
  local win = api.nvim_get_current_win()
  local range = { row, math.min(start, stop), math.abs(stop - start) + 1 }
  local ids = {
    vim.fn.matchaddpos("Comment", { range }, 10),
    vim.fn.matchaddpos("Constant", first, 11),
  }
  if #second > 0 then table.insert(ids, vim.fn.matchaddpos("Define", second, 11)) end
  vim.cmd.redraw()

  -- 原生查找结束后移除提示，取消、未命中或光标未移动时同样清理。
  vim.schedule(function()
    if not api.nvim_win_is_valid(win) then return end
    for _, id in ipairs(ids) do
      if type(id) == "number" and id > 0 then vim.fn.matchdelete(id, win) end
    end
  end)
end

-- 只添加提示，移动、次数和操作符仍交给原生 f/F/t/T。
for key, desc in pairs {
  f = "Find character forward",
  F = "Find character backward",
  t = "Move before next character",
  T = "Move after previous character",
} do
  map({ "n", "x", "o" }, key, function()
    if vim.bo.buftype == "" then highlight(key == "f" or key == "t") end
    return key
  end, desc, { expr = true })
end
