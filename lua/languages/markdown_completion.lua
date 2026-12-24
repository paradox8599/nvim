-- Markdown 行内链接补全。仅在目标位置切换原生补全源，不占用确认键或 HTML 的 omnifunc。
local api, fs = vim.api, vim.fs
local link = require "languages.markdown_link"

-- 保留可读的中文，空格、括号和 # 等按路径段编码。
local function encode(name)
  return (name:gsub("[^%w%._~%-%128-\255]", function(c) return ("%%%02X"):format(c:byte()) end))
end

-- 每次只列一层，图片仍允许进入子目录。用名称展示候选，插入编码后的路径。
local function paths(dir, image)
  local items = {}
  for name, kind in fs.dir(dir) do
    local folder = kind == "directory"
    if name ~= ".git" and (folder or not image or link.is_image(name)) then
      local suffix = folder and "/" or ""
      table.insert(items, { word = encode(name) .. suffix, abbr = name .. suffix })
    end
  end
  return items
end

-- 只在输入 # 时解析目标文件，不为补全打开新缓冲区。优先读取未保存的版本。
local function anchors(path)
  local source
  if path then
    if vim.filetype.match { filename = path } ~= "markdown" then return {} end
    local buf = vim.fn.bufnr(path)
    local loaded = buf > 0 and api.nvim_buf_is_loaded(buf)
    if loaded then
      if not vim.b[buf].ts_highlight then return {} end
    else
      local stat = vim.uv.fs_stat(path)
      if not stat or stat.type ~= "file" or stat.size >= 256 * 1024 then return {} end
    end
    source = require("languages.markdown_project").read(path, loaded and buf or nil)
  end
  local items = {}
  for _, item in ipairs(require("languages.markdown_headings").anchors(source)) do
    if item.slug ~= "" then
      table.insert(items, { word = item.slug, menu = item.text, icase = 1 })
    end
  end
  return items
end

-- Markdown 注入语言可能是代码块内部的语言，先检查主树，再排除行内代码。
local function in_code(row, col)
  local pos = { row - 1, col }
  local node = vim.treesitter.get_node { pos = pos }
  while node do
    if node:type() == "fenced_code_block" or node:type() == "indented_code_block" then
      return true
    end
    node = node:parent()
  end
  node = vim.treesitter.get_node { pos = pos, ignore_injections = false }
  return node and node:type() == "code_span"
end

-- 以 / 或 # 开始新一段，后续输入由原生菜单过滤，避免每次按键重新读盘。
local function context()
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local line = api.nvim_get_current_line()
  if not line:find("](", 1, true) then return end
  local label, dest = line:sub(1, col):match "(!?%b[])%(<?([^%s()<>?]*)$"
  if not label or dest:match "^%a[%w+.-]*:" or dest:sub(1, 1) == "/" then return end
  local image = label:sub(1, 1) == "!"
  local target = dest:match "^([^#]*)#"
  if image and target then return end
  local prefix = target and target .. "#" or dest:match "^.*/" or ""
  local start = col - #dest + #prefix
  return {
    row = row,
    start = start,
    base = col - #dest,
    prefix = prefix,
    target = target,
    image = image,
  }
end

local function candidates(ctx)
  local dir = vim.fn.expand "%:p:h"
  local function absolute(path)
    return fs.normalize(fs.abspath(vim.uri.decode(path), { cwd = dir }), { expand_env = false })
  end
  if ctx.target then return anchors(ctx.target ~= "" and absolute(ctx.target) or nil) end
  return paths(ctx.prefix == "" and dir or absolute(ctx.prefix), ctx.image)
end

return function()
  local active, previous
  vim.bo.completefunc = function(findstart)
    if not active then return -3 end
    if findstart == 1 then return active.start end
    return active.words
  end
  local function restore()
    if previous then vim.bo.complete = previous end
    previous, active = nil, nil
  end
  local function update(event)
    if event.event == "InsertLeave" or not vim.bo.autocomplete or not vim.b.ts_highlight then
      return restore()
    end
    -- Ctrl-n/p 只预览候选，确认目录后才进入下一级。
    if
      active
      and vim.fn.pumvisible() == 1
      and vim.fn.complete_info({ "selected" }).selected >= 0
    then
      return
    end
    local ctx = context()
    if not ctx then return restore() end
    if
      active
      and active.row == ctx.row
      and active.start == ctx.start
      and active.prefix == ctx.prefix
    then
      return
    end
    if in_code(ctx.row, ctx.base - 1) then return restore() end
    previous = previous or vim.bo.complete
    vim.bo.complete = "F"
    active = ctx
    -- 输入尚未完成的目录可能不存在，保持安静。
    local ok, words = pcall(candidates, ctx)
    ctx.words = ok and words or {}
    -- 自动配对会把光标移回括号内，原生自动补全不会在这次移动后主动弹出。
    if #ctx.words > 0 and vim.fn.col "." == ctx.start + 1 and vim.fn.pumvisible() == 0 then
      vim.fn.complete(ctx.start + 1, ctx.words)
    end
  end
  local id = api.nvim_create_autocmd(
    { "CursorMovedI", "TextChangedI", "TextChangedP", "InsertLeave" },
    {
      buffer = 0,
      callback = update,
    }
  )
  vim.b.undo_ftplugin = vim.b.undo_ftplugin
    .. ("\ncall nvim_del_autocmd(%d)\nsetlocal completefunc< complete<"):format(id)
end
