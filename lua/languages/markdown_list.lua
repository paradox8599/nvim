-- Markdown 行尾回车和普通模式 o 共用续写规则。换行和缩进交给 Neovim。
local M = {}

-- 空项原地退出，保留缩进和外层引用。用黑洞寄存器，避免覆盖刚复制的内容。
local function finish(key, outer)
  return (key == "o" and "" or vim.keycode "<Esc>") .. '"_cc' .. outer
end

-- 只递增当前编号，保留前导零和原来的 . 或 )，不重排后续列表。
local function increment(digits) return string.format("%0" .. #digits .. "d", tonumber(digits) + 1) end

local function continuation(key)
  if vim.bo.buftype ~= "" or not vim.b.ts_highlight then return end
  local line = vim.api.nvim_get_current_line()
  if key == "\r" and vim.fn.col "." <= #line then return end
  local indent, quote, text = line:match "^(%s*)([>%s]*)(.*)$"
  if quote == "" and not text:match "^[*+%-%d]" then return end

  -- 查询 Markdown 主语法树，跳过代码块、分隔线和文档头中的相似文本。
  local row = vim.fn.line "." - 1
  local start = #indent + #quote
  local col = math.min(start, #line - 1)
  local tree = vim.treesitter.get_parser(0, "markdown"):parse()[1]
  local node = tree:root():named_descendant_for_range(row, col, row, col + 1)
  if not node then return end

  if node:type():match "^list_marker_" then
    -- 列表标记节点包含后面的空格。空任务框没有独立语法节点，单独识别。
    local _, stop = node:end_()
    local marker = line:sub(start + 1, stop)
    if not marker:match "%s$" then return end
    local body = line:sub(stop + 1)
    if body:match "^%s*$" or body:match "^%[[ xX]%]%s*$" then return finish(key, quote) end
    local task = body:match "^%[[ xX]%]%s" and "[ ] " or ""
    return key .. quote .. marker:gsub("^%d+", increment) .. task
  end

  -- 后续引用行的 > 可能属于 block_continuation。沿父节点确认引用，空行退出一层。
  if quote == "" then return end
  while node do
    local kind = node:type()
    if kind == "fenced_code_block" or kind == "indented_code_block" then return end
    if kind == "block_quote" then
      if text == "" then return finish(key, (quote:gsub(">%s*$", ""))) end
      return key .. quote
    end
    node = node:parent()
  end
end

-- 不覆盖带次数的 o，也不在折叠区域下复制首行的标记。
function M.below()
  if vim.v.count > 0 or vim.fn.foldclosed "." ~= -1 then return "o" end
  return continuation "o" or "o"
end

-- 在回车真正执行时取行内容，避免连续输入时表达式映射提前读到上一次的空项。
function M.newline() vim.api.nvim_feedkeys(continuation "\r" or "\r", "in", false) end

return M
