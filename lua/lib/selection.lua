-- 可视选区。读取原文时保留 Neovim 对块选区的空格填充；编辑时只取完整字符。
local fn = vim.fn
local M = {}

local function region(get)
  return get(fn.getpos "v", fn.getpos ".", {
    type = fn.mode(),
    exclusive = vim.o.selection == "exclusive",
  })
end

function M.leave() vim.cmd.normal { args = { vim.keycode "<Esc>" }, bang = true } end

function M.text() return table.concat(region(fn.getregion), "\n") end

-- 行号和字节列从 1 开始，包含末列。空行也保留，方便调用者一次写回连续的多行。
function M.rows()
  local rows = {}
  for i, range in ipairs(region(fn.getregionpos)) do
    local left, right = range[1], range[2]
    local line = fn.getline(left[2])
    local first, last = math.max(1, left[3]), right[3]
    -- 第 4 项非零表示只选中了部分 Tab 或宽字符，跳过该字符。
    if left[4] > 0 then first = first + fn.byteidx(line:sub(first), 1) end
    if right[4] > 0 then last = last - 1 end
    rows[i] = { lnum = left[2], line = line, first = first, last = last }
  end
  return rows
end

return M
