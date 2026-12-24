-- Markdown 普通模式回车。仅在链接上跳转，其他位置沿用原生回车。
local api = vim.api
local ts = vim.treesitter

-- 只查正文的行内语法树，排除行内代码和围栏中的 Markdown 示例。
local function destination()
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local parser = ts.get_parser(0, "markdown")
  if not parser then return end
  parser:parse { row - 1, row }
  local inline = parser:children().markdown_inline
  local node = inline and inline:named_node_for_range { row - 1, col, row - 1, col + 1 }
  while node do
    if node:type() == "uri_autolink" then return ts.get_node_text(node, 0):sub(2, -2) end
    if node:type() == "inline_link" then
      for child in node:iter_children() do
        if child:type() == "link_destination" then
          -- 尖括号允许路径中有空格，反斜杠可转义括号等标点。
          local url = ts.get_node_text(child, 0):gsub("^<(.*)>$", "%1")
          return (url:gsub("\\(%p)", "%1"))
        end
      end
    end
    node = node:parent()
  end
end

-- 本地路径相对当前文档解析。先拆分锚点，再解码文件名中的 %23 等字符。
local function follow(url)
  local path, fragment = url:match "^([^#]*)#?(.*)$"
  local current = api.nvim_get_current_buf()
  if path ~= "" then
    path = vim.fs.abspath(vim.uri.decode(path), { cwd = vim.fn.expand "%:p:h" })
    if vim.fn.filereadable(path) == 0 then
      return vim.notify("Cannot read file: " .. path, vim.log.levels.WARN)
    end
    -- 通过缓冲区编号打开，文件名中的空格和特殊字符按字面处理。
    local buf = vim.fn.bufadd(path)
    if buf ~= current then
      vim.bo[buf].buflisted = true
      vim.cmd.buffer(buf)
    end
  end
  if fragment == "" then return end

  -- 支持源码行号 #L42 和文档标题。跨文件时只记录一次跳转，Ctrl-o 直接返回原链接。
  fragment = vim.uri.decode(fragment)
  local row = tonumber(fragment:match "^L(%d+)$")
    or require("languages.markdown_headings").find(fragment)
  if not row or row < 1 or row > api.nvim_buf_line_count(0) then
    return vim.notify("Link target not found: #" .. fragment, vim.log.levels.WARN)
  end
  vim.cmd.normal {
    args = { row .. "G0zvzz" },
    bang = true,
    mods = { keepjumps = api.nvim_get_current_buf() ~= current },
  }
end

return function()
  local url = vim.v.count == 0 and vim.b.ts_highlight and destination()
  if not url then
    vim.cmd.normal { args = { vim.v.count1 .. "\r" }, bang = true }
  elseif url:lower():match "^https?://" then
    -- 仅网页交给系统浏览器，其他外部协议仍可手动使用 gx。
    local _, err = vim.ui.open(url)
    if err then vim.notify(err, vim.log.levels.WARN) end
  elseif url:match "^%a[%w+.-]+:" then
    vim.notify("Use gx to open this link", vim.log.levels.INFO)
  else
    follow(url)
  end
end
