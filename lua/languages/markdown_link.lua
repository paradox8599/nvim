-- Markdown 普通模式回车。仅在链接上跳转，其他位置沿用原生回车。
local api = vim.api
local ts = vim.treesitter
local M = {}

-- 图片预览、跳转和批量重命名共用 Markdown 的转义规则。
function M.unescape(raw) return (raw:gsub("^<(.*)>$", "%1"):gsub("\\(%p)", "%1")) end

-- URL 解码不处理 Markdown 字符实体。只检查路径；查询或锚点里的实体可原样保留。
-- 由语法树区分实体与反斜杠转义的 &，数字实体的 & 在其自身的 # 之前。
function M.path_has_entity(node, raw)
  if not raw:find "&" then return false end
  local _, _, start = node:start()
  local stop = raw:find "[?#]" or #raw + 1
  for child in node:iter_children() do
    local _, _, first = child:start()
    if first - start + 1 >= stop then break end
    if child:type() == "entity_reference" or child:type() == "numeric_character_reference" then
      return true
    end
  end
  return false
end

-- 补全和图片改名共用路径段编码。保留中文，转义可能截断 Markdown 链接的括号等标点。
function M.encode_name(name)
  return (name:gsub("[^%w%._~%-%128-\255]", function(c) return ("%%%02X"):format(c:byte()) end))
end

-- 本地文件没有查询参数。先拆分再解码，保留文件名中的 %3F 和 %23。
local function local_target(url) return url:match "^[^?#]*", url:match "#(.*)$" end

-- 先解码整个目录再按段编码，兼容 assets%2Fold.png。标题在语法节点以外。
function M.renamed_destination(raw, name)
  local angled = raw:sub(1, 1) == "<" and raw:sub(-1) == ">"
  local body = angled and raw:sub(2, -2) or raw
  local tail = body:match "(\\?[?#].*)$" or ""
  local path = vim.uri.decode(local_target(M.unescape(raw)))
  if vim.fn.has "win32" == 1 then path = path:gsub("\\", "/") end
  local prefix = (path:match "^.*/" or ""):gsub("[^/]+", M.encode_name)
  local target = prefix .. M.encode_name(name) .. tail
  return angled and "<" .. target .. ">" or target
end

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
          local raw = ts.get_node_text(child, 0)
          if kind == "image" and M.path_has_entity(child, raw) then
            return nil, "Cannot resolve character references in this image path"
          end
          return M.unescape(raw)
        end
      end
    end
    node = node:parent()
  end
end

-- 本地路径相对当前文档解析。
local function follow(url)
  local path, fragment = local_target(url)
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
  if not fragment or fragment == "" then return end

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

-- 反向链接和图片管理只处理本地目标。先拆查询与锚点再解码，避免误切文件名中的 %23。
function M.references(doc, visit)
  local parser = require("languages.markdown_project").parse(doc.text)
  parser:for_each_tree(function(tree, lang)
    local query = ts.query.parse(lang:lang(), "(link_destination) @path")
    for _, node in query:iter_captures(tree:root(), doc.text) do
      local raw = ts.get_node_text(node, doc.text)
      local url = M.unescape(raw)
      if not url:match "^%a[%w+.-]*:" and not url:match "^//" then
        local src, fragment = local_target(url)
        local path = doc.path
        if src ~= "" then
          -- 先由文件系统解析目录别名和 ..，提前折叠可能指向另一个文件。
          path = vim.fs.abspath(vim.uri.decode(src), { cwd = vim.fs.dirname(doc.path) })
        end
        visit(path, node, raw, fragment)
      end
    end
  end)
end

-- 文档反链只列其他文件；章节反链也包含本文目录等指向该标题的链接。
function M.backlinks(section)
  local target = api.nvim_buf_get_name(0)
  local headings = require "languages.markdown_headings"
  local anchor
  if section then
    local current = vim.b.ts_highlight and headings.current()
    if current then
      for _, item in ipairs(headings.anchors()) do
        if item.pos[1] == current.pos[1] then
          anchor = item.slug
          break
        end
      end
    end
    if not anchor or anchor == "" then return vim.notify "No section anchor here" end
  end
  local title = anchor and "Links to #" .. anchor or "Links to " .. vim.fs.basename(target)
  require("languages.markdown_project").pick(title, "]", function(doc, items)
    if not anchor and doc.path == target then return end
    M.references(doc, function(path, node, _, fragment)
      if vim.fs.normalize(path, { plain = true }) ~= target then return end
      if anchor and (not fragment or headings.normalize(vim.uri.decode(fragment)) ~= anchor) then
        return
      end
      local row, col, offset = node:start()
      local line = vim.trim(doc.text:match("[^\n]*", offset - col + 1))
      table.insert(items, {
        file = doc.path,
        buf = doc.buf,
        pos = { row + 1, col },
        text = line,
        line = line,
      })
    end)
  end)
end

-- 图片管理只识别与预览相同的本地图像格式。
local formats = { "png", "jpg", "jpeg", "webp", "gif", "bmp", "avif", "heic", "tiff" }
function M.is_image(path) return vim.tbl_contains(formats, vim.fn.fnamemodify(path, ":e"):lower()) end

function M.image_path()
  local src, err
  if vim.b.ts_highlight then
    src, err = destination "image"
  end
  if not src or src:match "^%a[%w+.-]*:" or src:match "^//" then
    vim.notify(err or "Place the cursor on a local Markdown image")
    return
  end
  local file = local_target(src)
  local path = vim.fs.abspath(vim.uri.decode(file), { cwd = vim.fn.expand "%:p:h" })
  if not M.is_image(path) then
    vim.notify("Unsupported image format: " .. path, vim.log.levels.WARN)
    return
  end
  if vim.fn.filereadable(path) == 0 then
    vim.notify("Cannot read image: " .. path, vim.log.levels.WARN)
    return
  end
  return path
end

-- 仅按键时预览当前本地图片。不为滚动文档下载远程资源，也不读取普通链接。
function M.preview()
  local path = M.image_path()
  if not path then return end
  M.show_image(path)
end

function M.show_image(path)
  local ext = vim.fn.fnamemodify(path, ":e"):lower()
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
      border = vim.o.winborder,
      keys = { ["<Esc>"] = "close" },
    }
    snacks.image.buf.attach(win.buf, { src = path })
  end)
end

return M
