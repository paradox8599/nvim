-- Markdown 普通模式回车。仅在链接上跳转，其他位置沿用原生回车。
local api = vim.api
local ts = vim.treesitter
local M = {}

-- 只查正文的行内语法树，排除行内代码和围栏中的 Markdown 示例。
local function destination(kind)
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local parser = ts.get_parser(0, "markdown")
  if not parser then return end
  parser:parse { row - 1, row }
  local inline = parser:children().markdown_inline
  local node = inline and inline:named_node_for_range { row - 1, col, row - 1, col + 1 }
  while node do
    if kind == "inline_link" and node:type() == "uri_autolink" then
      return ts.get_node_text(node, 0):sub(2, -2)
    end
    if node:type() == kind then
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

function M.open()
  local url = vim.v.count == 0 and vim.b.ts_highlight and destination "inline_link"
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

-- 仅按键时预览当前本地图片。不为滚动文档下载远程资源，也不读取普通链接。
function M.preview()
  local src = vim.b.ts_highlight and destination "image"
  if not src or src:match "^%a[%w+.-]*:" or src:match "^//" then
    return vim.notify "Place the cursor on a local Markdown image"
  end
  local path = vim.fs.abspath(vim.uri.decode(src:match "^[^#?]*"), { cwd = vim.fn.expand "%:p:h" })
  local ext = vim.fn.fnamemodify(path, ":e"):lower()
  if
    not vim.tbl_contains(
      { "png", "jpg", "jpeg", "webp", "gif", "bmp", "avif", "heic", "tiff" },
      ext
    )
  then
    return vim.notify("Unsupported image format: " .. ext, vim.log.levels.WARN)
  end
  if vim.fn.filereadable(path) == 0 then
    return vim.notify("Cannot read image: " .. path, vim.log.levels.WARN)
  end

  -- 终端能力由 Snacks 异步检测。缺少图形协议或格式转换工具时交给系统查看器。
  local snacks = require "plugins.snacks"
  local buf = api.nvim_get_current_buf()
  snacks.image.terminal.detect(function()
    if api.nvim_get_current_buf() ~= buf then return end
    local convert = vim.fn.executable "magick" == 1 or vim.fn.executable "convert" == 1
    if not snacks.image.supports_terminal() or (ext ~= "png" and not convert) then
      local _, err = vim.ui.open(path)
      if err then vim.notify(err, vim.log.levels.WARN) end
      return
    end
    local win = snacks.win {
      title = " " .. vim.fs.basename(path) .. " ",
      width = 0.8,
      height = 0.8,
      border = "rounded",
      keys = { ["<Esc>"] = "close" },
    }
    snacks.image.buf.attach(win.buf, { src = path })
  end)
end

-- 只读取系统剪贴板中的单个网页地址。括号用尖括号包住，避免提前结束链接。
function M.wrap()
  local url = vim.trim(vim.fn.getreg "+")
  if not url:lower():match "^https?://[^/%s]+" or url:find '[%s%c<>"]' then
    return vim.notify("Copy an HTTP or HTTPS URL first", vim.log.levels.WARN)
  end
  if url:find "[()]" then url = "<" .. url .. ">" end

  -- getregionpos 统一正反选和多字节字符的字节列。不修改寄存器或拆开多段正文。
  local mode = vim.fn.mode()
  local rows = vim.fn.getregionpos(vim.fn.getpos "v", vim.fn.getpos ".", {
    type = mode,
    exclusive = vim.o.selection == "exclusive",
  })
  if mode == vim.keycode "<C-v>" or #rows ~= 1 then
    return vim.notify("Select text on a single line", vim.log.levels.WARN)
  end
  local start, stop = rows[1][1], rows[1][2]
  local row, first, last = start[2] - 1, start[3] - 1, stop[3]
  local label = api.nvim_get_current_line():sub(first + 1, last)
  if not label:find "%S" then return end
  label = label:gsub("([%[%]])", "\\%1")
  vim.cmd.normal { args = { vim.keycode "<Esc>" }, bang = true }
  api.nvim_buf_set_text(0, row, first, row, last, { "[" .. label .. "](" .. url .. ")" })
  api.nvim_win_set_cursor(0, { row + 1, first })
end

return M
