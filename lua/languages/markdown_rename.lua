-- 图片改名的写入阶段。只保存已确认的文档，失败时保留原始字节，不覆盖现场。
local api, uv, fs = vim.api, vim.uv, vim.fs
local project = require "languages.markdown_project"

local function unchanged(path, original)
  local current = uv.fs_lstat(path)
  if current and current.nlink > 1 then error("Hard-linked file: " .. path, 0) end
  if
    not current
    or not original
    or current.type ~= "file"
    or current.dev ~= original.dev
    or current.ino ~= original.ino
    or current.size ~= original.size
    or not vim.deep_equal(current.mtime, original.mtime)
    or not vim.deep_equal(current.ctime, original.ctime)
  then
    error("File changed during rename: " .. path, 0)
  end
end

local function check(doc)
  local buf = doc.buf
  local bo = vim.bo[buf]
  if
    not api.nvim_buf_is_loaded(buf)
    or api.nvim_buf_get_name(buf) ~= doc.path
    or bo.modified
    or vim.b[buf].disk_conflict
    or bo.readonly
    or not bo.modifiable
    or bo.buftype ~= ""
    or vim.fn.filewritable(doc.path) ~= 1
    or project.read(doc.path, buf) ~= doc.text
    or project.read(doc.path) ~= doc.text
  then
    error("Save or reload this file first: " .. doc.path, 0)
  end
  unchanged(doc.path, doc.original)
end

local function save(doc)
  if
    api.nvim_get_current_buf() ~= doc.buf
    or api.nvim_buf_get_name(doc.buf) ~= doc.path
    or project.read(doc.path, doc.buf) ~= doc.updated
  then
    error("Unexpected buffer edits: " .. doc.path, 0)
  end
  -- 文本比较会忽略 BOM、CRLF 和末尾换行。写入前按字节核对原件仍与备份一致。
  if
    vim.b[doc.buf].disk_conflict
    or not vim.deep_equal(vim.fn.readfile(doc.backup, "b"), vim.fn.readfile(doc.path, "b"))
  then
    error("File changed during rename: " .. doc.path, 0)
  end
  unchanged(doc.path, doc.original)
  vim.cmd "silent noautocmd update"
end

local function update(doc)
  check(doc)
  api.nvim_buf_call(doc.buf, function()
    for i = #doc.edits, 1, -1 do
      local edit = doc.edits[i]
      api.nvim_buf_set_text(doc.buf, edit.row, edit.col, edit.last, edit.stop, { edit.text })
    end
    -- 尊重原文件是否有末尾换行，写入失败也恢复缓冲区选项。
    local bo = vim.bo[doc.buf]
    local fixeol = bo.fixeol
    bo.fixeol = false
    local ok, err = pcall(save, doc)
    bo.fixeol = fixeol
    if not ok then error(err, 0) end
  end)
  if vim.bo[doc.buf].modified or project.read(doc.path) ~= doc.updated then
    error("Could not verify saved links: " .. doc.path, 0)
  end
end

return function(old, new, original, changes, root, keep)
  local dir, copy, active
  local saved = 0
  local function apply()
    local base = assert(uv.fs_realpath(root))
    local parent = assert(uv.fs_realpath(fs.dirname(new)))
    unchanged(old, original)
    for _, doc in ipairs(changes) do
      local file = uv.fs_realpath(doc.path)
      if not file or not project.contains(base, file) then
        error("Invalid document path: " .. doc.path, 0)
      end
      for _, target in ipairs(doc.targets) do
        if uv.fs_realpath(fs.dirname(target)) ~= parent then
          error("Cannot verify new image link in " .. doc.path, 0)
        end
      end
      unchanged(doc.path, doc.original)
      doc.buf = vim.fn.bufadd(doc.path)
      vim.fn.bufload(doc.buf)
      check(doc)
    end

    -- 首次写入前备齐所有原件。独立临时目录不参与项目扫描，失败后可手工比较恢复。
    dir = assert(uv.fs_mkdtemp(fs.joinpath(assert(uv.os_tmpdir()), "nvim-markdown-XXXXXX")))
    for i, doc in ipairs(changes) do
      local backup = fs.joinpath(dir, i .. ".md")
      assert(uv.fs_copyfile(doc.path, backup, { excl = true }))
      doc.backup = backup
      unchanged(doc.path, doc.original)
    end
    unchanged(old, original)
    assert(uv.fs_copyfile(old, new, { excl = true }))
    copy = assert(uv.fs_lstat(new))
    for i, doc in ipairs(changes) do
      active = doc
      update(doc)
      saved, active = i, nil
    end
    -- 防止写入期间目录别名被改指到其他位置，或之前已保存的文档被再次修改。
    for _, doc in ipairs(changes) do
      for _, target in ipairs(doc.targets) do
        unchanged(target, copy)
      end
      if project.read(doc.path) ~= doc.updated then
        error("Document changed during rename: " .. doc.path, 0)
      end
    end
    unchanged(old, original)
    unchanged(new, copy)
    if not keep then assert(uv.fs_unlink(old)) end
  end

  local ok, err = pcall(apply)
  if dir and (ok or not active and saved == 0) then
    for _, doc in ipairs(changes) do
      if doc.backup then uv.fs_unlink(doc.backup) end
    end
    if not uv.fs_rmdir(dir) then
      vim.notify("Check leftover backups: " .. dir, vim.log.levels.WARN)
    end
  end
  if ok then
    return vim.notify(
      keep and ("Updated links; kept old image: " .. old) or ("Renamed image: " .. fs.basename(new))
    )
  end
  if not active and saved == 0 then
    return vim.notify("Image rename stopped: " .. tostring(err), vim.log.levels.ERROR)
  end

  local function image_status(path)
    return (uv.fs_lstat(path) and "Image retained: " or "Image missing: ") .. path
  end
  local lines = {
    ("Image rename stopped: saved %d/%d. See Space fn for recovery."):format(saved, #changes),
    tostring(err):match "^[^\n]*",
    image_status(old),
    image_status(new),
    "Compare with these temporary originals before restoring:",
  }
  for i, doc in ipairs(changes) do
    local status = i <= saved and "Saved"
      or doc == active and "Check buffer and disk"
      or "Not edited"
    table.insert(lines, status .. ": " .. doc.path .. " <- " .. doc.backup)
  end
  vim.notify(table.concat(lines, "\n"), vim.log.levels.ERROR)
end
