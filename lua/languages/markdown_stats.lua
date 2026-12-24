-- 按需统计正文和标题。只取 Markdown 行内树，跳过代码块、文档头和链接定义。
local project = require "languages.markdown_project"
local skip = vim.treesitter.query.parse(
  "markdown_inline",
  [[
  [(code_span) (link_destination) (link_title) (link_label) (uri_autolink)
   (email_autolink) (html_tag) (entity_reference)] @skip
]]
)

-- 保留链接显示文字，忽略目标地址和行内代码。
local function prose(text)
  local parts = {}
  project.parse(text):for_each_tree(function(tree, lang)
    if lang:lang() ~= "markdown_inline" then return end
    local root = tree:root()
    local _, _, start, _, _, stop = root:range(true)
    for _, node in skip:iter_captures(root, text) do
      local _, _, first, _, _, last = node:range(true)
      if first > start then table.insert(parts, text:sub(start + 1, first)) end
      start = math.max(start, last)
    end
    table.insert(parts, text:sub(start + 1, stop))
  end)
  return table.concat(parts, " "):gsub("https?://%S+", "")
end

-- 只检查三、四字节字符，避免在长文档中逐字执行正则替换。
local function count_han(text)
  local count = 0
  for char in text:gmatch "[\224-\244][\128-\191]+" do
    local n = vim.fn.char2nr(char)
    if
      n >= 0x3400 and n <= 0x4dbf
      or n >= 0x4e00 and n <= 0x9fff
      or n >= 0xf900 and n <= 0xfaff
      or n >= 0x20000 and n <= 0x2fa1f
      or n >= 0x30000 and n <= 0x3347f
    then
      count = count + 1
    end
  end
  return count
end

-- 混排阅读时间按每分钟 400 个汉字、220 个英文单词估算，向上取整。
return function()
  local text = prose(project.read("", vim.api.nvim_get_current_buf()))
  local chars = count_han(text)
  local _, words = text:gsub("[A-Za-z]+['%-]?[A-Za-z]*", "")
  local minutes = math.ceil(chars / 400 + words / 220)
  vim.notify(("%d Han · %d words · ~%d min"):format(chars, words, minutes))
end
