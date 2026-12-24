-- Markdown 行级文本对象。普通操作符和可视选择共用同一套边界。
local api = vim.api
local M = {}

-- 内部只选正文，保留标题与相邻空行；整个章节包含子章节和尾随空行。
local function section(inner)
  local item = require("languages.markdown_headings").current()
  if not item then return end
  if not inner then return item.pos[1], item.last end
  local first, last = vim.fn.nextnonblank(item.body), vim.fn.prevnonblank(item.last)
  if first >= item.body and first <= last then return first, last end
end

-- 只检查 Markdown 主树，避免光标落在嵌入语言上时找不到围栏。
local function code(inner)
  local row = vim.fn.line "." - 1
  local col = math.max(0, #api.nvim_get_current_line() - 1)
  local root = vim.treesitter.get_parser(0, "markdown"):parse()[1]:root()
  local node = root:named_descendant_for_range(row, col, row, col)
  while node do
    local first, _, last = node:range()
    if node:type() == "indented_code_block" then
      return first + 1, vim.fn.prevnonblank(last)
    elseif node:type() == "fenced_code_block" then
      if not inner then return first + 1, last end
      -- 未闭合的代码块也能复制到文件末尾，不丢掉最后一行。
      for child in node:iter_children() do
        if child:type() == "code_fence_content" then return first + 2, child:end_() end
      end
      return
    end
    node = node:parent()
  end
end

local function range(key)
  if vim.bo.filetype ~= "markdown" or not vim.b.ts_highlight then return end
  local find = key:sub(2) == "h" and section or code
  local first, last = find(key:sub(1, 1) == "i")
  if first and first <= last then return first, last end
end

-- 无目标时先取消操作符，避免清空寄存器或误入插入模式。点号重复时重新定位。
function M.motion(key)
  if not range(key) then return "<Esc>" end
  local reset = vim.fn.mode() == "n" and "" or "<Esc>"
  return reset .. ("<Cmd>lua require('languages.markdown_objects').select('%s')<CR>"):format(key)
end

-- 在选择边界展开折叠，防止只复制代码时带上围栏。
function M.select(key)
  local first, last = range(key)
  if not first then return end
  vim.cmd.normal {
    args = { ("%dGzvV%dGzv"):format(first, last) },
    bang = true,
    mods = { keepjumps = true },
  }
end

return M
