-- Markdown 本地图片管理。只在手动调用时扫描，按实际路径区分各目录中的同名图片。
local api, uv, fs = vim.api, vim.uv, vim.fs
local link = require "languages.markdown_link"
local project = require "languages.markdown_project"
local M = {}

-- 交给文件系统判断大小写和目录别名。不同卷上的 inode 可能相同。
local function identity(path)
  local stat = uv.fs_stat(path)
  if not stat or stat.type ~= "file" then return end
  if stat.ino == 0 or stat.ino >= 2 ^ 53 then return uv.fs_realpath(path) end
  return ("%d:%d"):format(stat.dev, stat.ino)
end

-- 只列出当前文档旁 assets/ 的候选图片；其他 Markdown 文档有引用时排除。
function M.unused()
  local dir = fs.joinpath(vim.fn.expand "%:p:h", "assets")
  if vim.fn.isdirectory(dir) == 0 then return vim.notify "No assets directory beside this file" end
  local candidates = {}
  for name, kind in fs.dir(dir) do
    if kind == "file" and link.is_image(name) then
      local path = fs.joinpath(dir, name)
      local key = identity(path)
      if key then candidates[key] = path end
    end
  end
  project.scan("]", function(doc)
    link.references(doc, function(path)
      local key = identity(path)
      if key then candidates[key] = nil end
    end)
  end, function()
    local files = vim.tbl_values(candidates)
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

-- 先在内存中拼好全文，按改写后的字节位置重新解析，逐个核对文档相对路径。
local function prepare(doc, old, new)
  local edits = {}
  link.references(doc, function(path, node, raw)
    if link.path_has_entity(node, raw) then
      doc.skipped_entity = true
      return
    end
    if identity(path) ~= old then return end
    if assert(uv.fs_lstat(path)).type == "link" then
      error("Cannot safely rename a linked image: " .. path, 0)
    end
    local row, col, first, last, stop, after = node:range(true)
    table.insert(edits, {
      row = row,
      col = col,
      last = last,
      stop = stop,
      first = first,
      after = after,
      text = link.renamed_destination(raw, fs.basename(new)),
    })
  end)
  if #edits == 0 then return end
  if doc.buf and (vim.bo[doc.buf].modified or vim.b[doc.buf].disk_conflict) then
    error("Save or reload this file first: " .. doc.path, 0)
  end
  if doc.stale then error("Reload this file first: " .. doc.path, 0) end
  table.sort(edits, function(a, b) return a.first < b.first end)
  local parts, targets, offset, delta = {}, {}, 0, 0
  for _, edit in ipairs(edits) do
    table.insert(parts, doc.text:sub(offset + 1, edit.first))
    table.insert(parts, edit.text)
    targets[edit.first + delta] = edit.text
    delta = delta + #edit.text - (edit.after - edit.first)
    offset = edit.after
  end
  table.insert(parts, doc.text:sub(offset + 1))
  doc.edits, doc.updated, doc.targets = edits, table.concat(parts), {}

  -- 新图还未创建。保留解析到的完整路径，在确认后和删除旧图前再次核对。
  link.references({ path = doc.path, text = doc.updated }, function(path, node, raw)
    local _, _, first = node:start()
    if targets[first] == raw and fs.basename(path) == fs.basename(new) then
      targets[first] = nil
      table.insert(doc.targets, path)
    end
  end)
  if next(targets) then error("Cannot verify new image link in " .. doc.path, 0) end
  return doc
end

local function rename(old, new, original)
  local changes, uncertain = {}, {}
  local key = identity(old)
  if not key then return vim.notify("Cannot read image: " .. old, vim.log.levels.ERROR) end
  project.scan("]", function(doc)
    if prepare(doc, key, new) then table.insert(changes, doc) end
    if doc.skipped_entity then table.insert(uncertain, doc.path) end
  end, function(root, skipped)
    if #changes == 0 then return vim.notify "No Markdown references found" end
    local prompt = {
      "Rename " .. fs.basename(old) .. " to " .. fs.basename(new) .. "?",
      "Ignored files and files outside the project will not be updated.",
      "Update and save:",
    }
    for _, doc in ipairs(changes) do
      table.insert(prompt, fs.relpath(root, doc.path))
    end
    local keep = #skipped > 0 or #uncertain > 0
    local buttons = "&Rename and remove old image\n&Keep old image too\n&Cancel"
    if #skipped > 0 then
      table.insert(prompt, "Some open files were excluded. Keep the old image for them:")
      for _, path in ipairs(skipped) do
        table.insert(prompt, fs.relpath(root, path))
      end
    end
    if #uncertain > 0 then
      table.insert(prompt, "Skipping paths with character references. Keep the old image for:")
      for _, path in ipairs(uncertain) do
        table.insert(prompt, fs.relpath(root, path))
      end
    end
    if keep then buttons = "&Update and keep old image\n&Cancel" end
    local choice = vim.fn.confirm(table.concat(prompt, "\n"), buttons, keep and 2 or 3)
    if choice ~= 1 and (keep or choice ~= 2) then return end
    local apply = require "languages.markdown_rename"
    apply(old, new, original, changes, root, keep or choice == 2)
  end, true)
end

-- 限制为项目中的普通图片文件。输入新名称即可，扩展名不变。
function M.rename()
  local path = link.image_path()
  if not path then return end
  local source = api.nvim_get_current_buf()
  local root = project.root()
  local stat = uv.fs_lstat(path)
  local base, old = uv.fs_realpath(root), uv.fs_realpath(path)
  if not stat or stat.type ~= "file" or not base or not old or not project.contains(base, old) then
    return vim.notify("Choose an image inside this project", vim.log.levels.WARN)
  end
  if stat.nlink > 1 then
    return vim.notify("Cannot rename a hard-linked image: " .. old, vim.log.levels.WARN)
  end
  local ext = "." .. vim.fn.fnamemodify(old, ":e")
  vim.ui.input({ prompt = "Image name", default = vim.fn.fnamemodify(old, ":t:r") }, function(value)
    if not value or api.nvim_get_current_buf() ~= source or project.root() ~= root then return end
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
    rename(old, new, stat)
  end)
end

return M
