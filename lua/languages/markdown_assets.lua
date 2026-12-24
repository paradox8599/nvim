-- Markdown 本地图片管理。只在手动调用时扫描，按实际路径区分各目录中的同名图片。
local api, uv, fs = vim.api, vim.uv, vim.fs
local link = require "languages.markdown_link"
local project = require "languages.markdown_project"
local M = {}

local function references(doc, visit)
  local parser = project.parse(doc.text)
  parser:for_each_tree(function(tree, lang)
    local query = vim.treesitter.query.parse(lang:lang(), "(link_destination) @path")
    for _, node in query:iter_captures(tree:root(), doc.text) do
      local raw = vim.treesitter.get_node_text(node, doc.text)
      local src = link.unescape(raw):match "^[^?#]*"
      if src ~= "" and not src:match "^%a[%w+.-]*:" and not src:match "^//" then
        local path = fs.abspath(vim.uri.decode(src), { cwd = fs.dirname(doc.path) })
        visit(fs.normalize(path, { expand_env = false }), node, raw)
      end
    end
  end)
end

-- 只列出当前文档旁 assets/ 的候选图片；其他 Markdown 文档有引用时排除。
function M.unused()
  local dir = fs.joinpath(vim.fn.expand "%:p:h", "assets")
  if vim.fn.isdirectory(dir) == 0 then return vim.notify "No assets directory beside this file" end
  local candidates = {}
  for name, kind in fs.dir(dir) do
    if kind == "file" and link.is_image(name) then candidates[fs.joinpath(dir, name)] = true end
  end
  project.scan("]", function(doc)
    references(doc, function(path) candidates[path] = nil end)
  end, function()
    local files = vim.tbl_keys(candidates)
    if #files == 0 then return vim.notify "No unreferenced images found" end
    table.sort(files)
    vim.ui.select(files, {
      prompt = "No Markdown references · Preview image",
      format_item = function(path) return fs.basename(path) end,
    }, function(path)
      if path then link.show_image(path) end
    end)
  end)
end

-- 执行前再次核对磁盘和缓冲区，不保存用户此前的编辑，不覆盖目标图片。
local function apply(old, new, changes, root)
  local base = assert(uv.fs_realpath(root))
  for _, doc in ipairs(changes) do
    -- 已打开的文档可能通过符号链接指向仓库外。
    local file = uv.fs_realpath(doc.path)
    if not file or not fs.relpath(base, file) then
      error("Invalid document path: " .. doc.path, 0)
    end
    local buf = vim.fn.bufadd(doc.path)
    vim.fn.bufload(buf)
    doc.buf = buf
    local bo = vim.bo[buf]
    if
      not api.nvim_buf_is_loaded(buf)
      or bo.modified
      or bo.readonly
      or not bo.modifiable
      or vim.fn.filewritable(doc.path) ~= 1
      or project.read(doc.path, buf) ~= doc.text
      or project.read(doc.path) ~= doc.text
    then
      error("Save or reload this file first: " .. doc.path, 0)
    end
  end
  -- 独占创建新图，全部文档写入成功后再移除旧名。中途写入失败时两种引用都有对应图片。
  local original = assert(uv.fs_lstat(old))
  assert(uv.fs_copyfile(old, new, { excl = true }))
  for _, doc in ipairs(changes) do
    vim.lsp.util.apply_text_edits(doc.edits, doc.buf, "utf-8")
    api.nvim_buf_call(doc.buf, function() vim.cmd "silent noautocmd update" end)
  end
  local current = assert(uv.fs_lstat(old))
  if
    current.ino ~= original.ino
    or current.size ~= original.size
    or not vim.deep_equal(current.mtime, original.mtime)
  then
    error("Image changed during rename; kept both copies", 0)
  end
  assert(uv.fs_unlink(old))
  vim.notify("Renamed image: " .. fs.basename(new))
end

-- 只替换文件名，保留链接原来的相对目录、尖括号、查询参数、锚点和标题。
local function rename(old, new)
  local changes = {}
  local name = vim.uri.encode(fs.basename(new), "rfc3986")
  project.scan("]", function(doc)
    local edits = {}
    references(doc, function(path, node, raw)
      if path ~= old then return end
      local target, tail = raw:match "^([^?#>]*)(.*)$"
      local prefix = target:match "^.*/" or target:match "^<" or ""
      local row, col, last, stop = node:range()
      table.insert(edits, {
        range = {
          start = { line = row, character = col },
          ["end"] = {
            line = last,
            character = stop,
          },
        },
        newText = prefix .. name .. tail,
      })
    end)
    if #edits > 0 then
      if doc.buf and vim.bo[doc.buf].modified then error("Save changes first: " .. doc.path, 0) end
      doc.edits = edits
      table.insert(changes, doc)
    end
  end, function(root)
    if #changes == 0 then return vim.notify "No Markdown references found" end
    local prompt =
      { "Rename " .. fs.basename(old) .. " to " .. fs.basename(new) .. "?", "Update and save:" }
    for _, doc in ipairs(changes) do
      table.insert(prompt, fs.relpath(root, doc.path))
    end
    if vim.fn.confirm(table.concat(prompt, "\n"), "&Rename\n&Cancel", 2) ~= 1 then return end
    local ok, err = pcall(apply, old, new, changes, root)
    if not ok then vim.notify("Image rename stopped: " .. tostring(err), vim.log.levels.ERROR) end
  end, true)
end

-- 限制为项目中的普通图片文件。输入新名称即可，扩展名不变。
function M.rename()
  local old = link.image_path()
  if not old then return end
  local root = project.root()
  local stat = uv.fs_lstat(old)
  local base, file = uv.fs_realpath(root), uv.fs_realpath(old)
  if not stat or stat.type ~= "file" or not base or not file or not fs.relpath(base, file) then
    return vim.notify("Choose an image inside this project", vim.log.levels.WARN)
  end
  local ext = "." .. vim.fn.fnamemodify(old, ":e")
  vim.ui.input({ prompt = "Image name", default = vim.fn.fnamemodify(old, ":t:r") }, function(value)
    if not value then return end
    local stem = vim.trim(value)
    if vim.endswith(stem, ext) then stem = stem:sub(1, -#ext - 1) end
    if stem == "" or stem:find '[%c/\\:*?"<>|]' or stem:match "[. ]$" then
      return vim.notify("Invalid image name", vim.log.levels.WARN)
    end
    local new = fs.joinpath(fs.dirname(old), stem .. ext)
    if new == old then return end
    if uv.fs_lstat(new) then
      return vim.notify("Image already exists: " .. stem .. ext, vim.log.levels.WARN)
    end
    rename(old, new)
  end)
end

return M
