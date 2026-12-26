-- 标题搜索、链接跳转和补全共用标题解析，包含未保存的修改。
local M = {}

-- bufnr 默认允许部分匹配和通配符。恢复搜索与跨文档补全都只读取指定文件。
function M.loaded_buffer(path)
  if path == "" then return end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_name(buf) == path then
      return buf
    end
  end
end

-- 标题搜索列表保留原文，锚点匹配时才处理大小写和标点。
function M.items(source)
  source = source or vim.api.nvim_get_current_buf()
  local buf = type(source) == "number" and source or nil
  local parser = buf and vim.treesitter.get_parser(buf, "markdown")
    or vim.treesitter.get_string_parser(source, "markdown")
  local tree = parser:parse()[1]
  local query = assert(vim.treesitter.query.get("markdown", "headings"))
  local items = {}
  for id, heading in query:iter_captures(tree:root(), source) do
    local level = tonumber(query.captures[id]:sub(2))
    local node = heading:field("heading_content")[1] or heading:named_child(0)
    -- 跨行处合成一个空格。行内连续空格只在显示时合并，锚点需要原来的数量。
    local title = vim.trim(vim.treesitter.get_node_text(node, source))
    if node:type() == "inline" then
      title = title:gsub("%f[%s]%s+#+$", "")
    elseif title:find "\n" then
      title = table.concat(vim.tbl_map(vim.trim, vim.split(title, "\n")), " ")
    end
    local container = heading:parent()
    while container and container:type() == "section" do
      container = container:parent()
    end
    local row = heading:start()
    table.insert(items, {
      buf = buf,
      pos = { row + 1, 0 },
      text = title:gsub("%s+", " "),
      raw_title = title,
      setext = heading:type() == "setext_heading",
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

-- 先在内存里调整整节，遇到越界的子标题时不写入任何修改。正文、引用、代码保持原样。
function M.shift(step)
  local api = vim.api
  local current = vim.b.ts_highlight and M.current()
  if not current then return vim.notify "No section here" end
  local start = current.pos[1] - 1
  local lines = api.nvim_buf_get_lines(0, start, current.last, false)
  local row, col = unpack(api.nvim_win_get_cursor(0))
  -- 从后往前处理，去掉下划线行不会改变前面标题的位置。
  local items = cache[api.nvim_get_current_buf()].items
  for i = #items, 1, -1 do
    local item = items[i]
    local at = item.pos[1] - start
    if at < 1 then break end
    if item.pos[1] <= current.last then
      local level = item.level + step
      if level < 1 or level > 6 then
        return vim.notify("Heading levels must stay between 1 and 6", vim.log.levels.WARN)
      end
      if not item.setext then
        lines[at] = lines[at]:gsub("^(%s*)#+", "%1" .. ("#"):rep(level))
        if row == item.pos[1] then col = math.max(0, col + step) end
      elseif level <= 2 then
        local underline = item.body - start - 1
        lines[underline] = lines[underline]:gsub("[=-]", level == 1 and "=" or "-")
      else
        -- 下划线只有两级。多行标题无法无损改为井号式，整次取消。
        if item.body ~= item.pos[1] + 2 then
          return vim.notify("Cannot convert a multiline heading to level 3", vim.log.levels.WARN)
        end
        lines[at] = lines[at]:gsub("^(%s*)", "%1### ")
        table.remove(lines, at + 1)
        if row == item.pos[1] then col = col + 4 end
        if row > item.pos[1] then row = row - 1 end
      end
    end
  end
  api.nvim_buf_set_lines(0, start, current.last, false, lines)
  api.nvim_win_set_cursor(0, { row, col })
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

-- 跳转和反向链接按同一规则比较锚点。每个空格各对应一个连字符。
function M.normalize(fragment) return (vim.fn.tolower(fragment):gsub(" ", "-")) end

-- rumdl MD051 使用链接文字（包括空图片说明）。下划线只在单词边界成对表示强调。
local emphasis = [=[\k\@<!\(_\{1,2}\)\([^_[:space:]][^_]*\)\1\k\@!]=]
local entities = { amp = "&", lt = "", gt = "", quot = "", apos = "", copy = "", nbsp = "" }

local function plain_title(title)
  local text = title:gsub("(%b[])%b[]", "%1"):gsub("%]%b()", "]")
  -- 暂时保护转义和行内代码里的下划线。代码里的尖括号不构成 HTML 标签。
  text = text:gsub("\\_", "\1"):gsub("(`+)(.-)%1", function(ticks, code)
    local literal = code:gsub("_", "\1"):gsub("[<>]", "")
    return ticks .. literal .. ticks
  end)
  if text:find "_" then text = vim.fn.substitute(text, emphasis, [[\2]], "g") end
  return text:gsub("\1", "_"):gsub("<[^%s<>][^<>]*>", ""):gsub("&(%w+);", entities)
end

-- 独立的 & 两侧各留一格。去掉标点后不再修剪或合并空格：
-- 「A & B」和「A !」分别是 a--b 和 a-。
local function anchor(title)
  local text = plain_title(title):gsub("%f[ ] +& +", "  ")
  local chars = vim.fn.split(text, [[\zs]])
  for i, char in ipairs(chars) do
    if char:byte() < 128 then
      if not char:find "[%w_ -]" then chars[i] = "" end
    else
      -- 保留中文等文字，排除空白、标点和表情（包括组合表情）。
      local class = vim.fn.charclass(char)
      if class == 0 or class == 1 or class == 3 then chars[i] = "" end
    end
  end
  return M.normalize(table.concat(chars))
end

function M.anchors(source)
  local items = M.items(source)
  local used = {}
  for _, item in ipairs(items) do
    local base = anchor(item.raw_title)
    -- 同名标题依次追加 -1、-2，跳过已经用过的锚点。
    local slug = base
    while used[slug] do
      used[base] = used[base] + 1
      slug = base .. "-" .. used[base]
    end
    item.slug = slug
    if slug ~= "" then used[slug] = 0 end
  end
  return items
end

function M.find(fragment)
  if vim.bo.filetype ~= "markdown" or not vim.b.ts_highlight then return end
  local target = M.normalize(fragment)
  for _, item in ipairs(M.anchors()) do
    if item.slug == target then return item.pos[1] end
  end
end

return M
