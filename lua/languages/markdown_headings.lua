-- 标题搜索与链接跳转共用当前缓冲区的标题，包含未保存的修改。
local M = {}

-- 标题搜索列表保留原文，锚点匹配时才处理大小写和标点。
function M.items()
  local buf = vim.api.nvim_get_current_buf()
  local tree = vim.treesitter.get_parser(buf, "markdown"):parse()[1]
  local query = assert(vim.treesitter.query.get("markdown", "headings"))
  local items = {}
  for id, heading in query:iter_captures(tree:root(), buf) do
    local level = tonumber(query.captures[id]:sub(2))
    local node = heading:field("heading_content")[1] or heading:named_child(0)
    -- 合并跨行标题，去掉井号式标题末尾可选的闭合标记。
    local text = vim.trim(vim.treesitter.get_node_text(node, buf)):gsub("%s+", " ")
    if node:type() == "inline" then text = text:gsub(" #+$", "") end
    local container = heading:parent()
    while container and container:type() == "section" do
      container = container:parent()
    end
    local row = heading:start()
    table.insert(items, {
      buf = buf,
      pos = { row + 1, 0 },
      text = text,
      level = level,
      body = heading:end_() + 1,
      nested = not container or container:type() ~= "document",
    })
  end
  return items
end

-- 井号标题和下划线标题统一按层级划分，引用和列表内部的标题不截断外层章节。
local cache = {}
vim.api.nvim_create_autocmd("BufUnload", {
  callback = function(event) cache[event.buf] = nil end,
})

local function sections(buf, tick)
  local items, stack = {}, {}
  local last = vim.api.nvim_buf_line_count(buf)
  for _, item in ipairs(M.items()) do
    if not item.nested then
      while #stack > 0 and stack[#stack].level >= item.level do
        table.remove(stack).last = item.pos[1] - 1
      end
      item.last = last
      item.parent = stack[#stack]
      table.insert(stack, item)
      table.insert(items, item)
    end
  end
  cache[buf] = { tick = tick, items = items }
  return items
end

-- 只在正文改动后重建索引。移动光标时二分查找最近的标题。
function M.current(reuse, row)
  local buf = vim.api.nvim_get_current_buf()
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local entry = cache[buf]
  local items = entry and (reuse or entry.tick == tick) and entry.items or sections(buf, tick)
  row = row or vim.fn.line "."
  local lo, hi = 1, #items
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    if items[mid].pos[1] <= row then
      lo = mid + 1
    else
      hi = mid - 1
    end
  end
  return items[hi]
end

-- 只与同一父标题下紧邻的同级章节交换，子章节随正文移动。
function M.move(step)
  local api = vim.api
  local current = vim.b.ts_highlight and M.current()
  if not current then return vim.notify "No section here" end
  local above = step < 0
  local other = M.current(false, above and current.pos[1] - 1 or current.last + 1)
  -- 上一节末尾可能是它的子章节。下移时也要防止越过父章节边界。
  while other and other.level > current.level do
    other = other.parent
  end
  if
    not other
    or other == current
    or other.level ~= current.level
    or other.parent ~= current.parent
  then
    return vim.notify(above and "No previous sibling section" or "No next sibling section")
  end

  -- 保留两节之间和文档结尾原有的空行。一次替换，按 u 即可整体撤销。
  local first, second = current, other
  if above then
    first, second = other, current
  end
  local start, middle = first.pos[1] - 1, second.pos[1] - 1
  local gap, stop = vim.fn.prevnonblank(first.last), vim.fn.prevnonblank(second.last)
  local lines = api.nvim_buf_get_lines(0, middle, stop, false)
  vim.list_extend(lines, api.nvim_buf_get_lines(0, gap, middle, false))
  vim.list_extend(lines, api.nvim_buf_get_lines(0, start, gap, false))
  local row, col = unpack(api.nvim_win_get_cursor(0))
  api.nvim_buf_set_lines(0, start, stop, false, lines)
  local offset = above and start - middle or stop - gap
  api.nvim_win_set_cursor(0, { math.min(row + offset, stop), col })
  vim.cmd.normal { args = { "zv" }, bang = true }
end

-- 插入期间沿用最近的索引，离开插入模式后再刷新，避免每次按键都扫描文档。
function M.path()
  local item = M.current(vim.fn.mode():sub(1, 1) == "i")
  if not item then return "" end
  if not item.path then
    local titles, node = {}, item
    while node do
      table.insert(titles, 1, node.text)
      node = node.parent
    end
    item.path = "  › " .. table.concat(titles, " › ")
  end
  return item.path
end

-- 常用 Markdown 标题锚点：保留中文和连字符，移除标点，空格转为连字符。
function M.find(fragment)
  if vim.bo.filetype ~= "markdown" or not vim.b.ts_highlight then return end
  local used = {}
  local target = vim.fn.tolower(fragment):gsub("%s+", "-")
  for _, item in ipairs(M.items()) do
    local text = item.text:gsub("%[([^%]]+)%]%b()", "%1")
    local plain = vim.fn.substitute(text, [[\%(\k\|[- ]\)\@!.]], "", "g")
    local base = vim.fn.tolower(vim.trim(plain)):gsub("%s+", "-")
    -- 同名标题依次追加 -1、-2，跳过已经用过的锚点。
    local slug = base
    while used[slug] do
      used[base] = used[base] + 1
      slug = base .. "-" .. used[base]
    end
    if slug == target then return item.pos[1] end
    used[slug] = 0
  end
end

return M
