-- 标题搜索与链接跳转共用当前缓冲区的标题，包含未保存的修改。
local M = {}

-- 标题搜索列表保留原文，锚点匹配时才处理大小写和标点。
function M.items()
  local buf = vim.api.nvim_get_current_buf()
  local tree = vim.treesitter.get_parser(buf, "markdown"):parse()[1]
  local query = assert(vim.treesitter.query.get("markdown", "headings"))
  local items = {}
  for id, node in query:iter_captures(tree:root(), buf) do
    local level = tonumber(query.captures[id]:sub(2))
    -- 合并跨行标题，去掉井号式标题末尾可选的闭合标记。
    local text = vim.trim(vim.treesitter.get_node_text(node, buf)):gsub("%s+", " ")
    if node:type() == "inline" then text = text:gsub(" #+$", "") end
    local row = node:start()
    table.insert(items, { buf = buf, pos = { row + 1, 0 }, text = text, level = level })
  end
  return items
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
