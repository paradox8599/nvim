-- 文件树和当前文件重命名共用 LSP 引用更新。移动前请求修改，成功后才应用到缓冲区。
local M = {}
local pending = {}

-- 只询问源文件所属的工作区，避免把路径发送给其他项目的语言服务。
local function workspace(client, path)
  for _, folder in ipairs(client.workspace_folders or {}) do
    local relative = vim.fs.relpath(vim.uri.to_fname(folder.uri), path)
    if relative then return relative end
  end
end

-- 遵守服务注册的文件类型和路径范围。部分服务使用绝对路径，部分使用相对路径。
local function matches(registration, path, relative, kind)
  if not registration then return false end
  for _, filter in ipairs(registration.filters) do
    local pattern = filter.pattern
    if
      (not filter.scheme or filter.scheme == "file")
      and (not pattern.matches or pattern.matches == kind)
    then
      local glob, full, rel = pattern.glob, path, relative
      if pattern.options and pattern.options.ignoreCase then
        glob, full, rel = glob:lower(), full:lower(), rel:lower()
      end
      local ok, matcher = pcall(vim.glob.to_lpeg, glob)
      if ok and (matcher:match(rel) or matcher:match(full)) then return true end
    end
  end
  return false
end

-- 只收集文本修改。移动文件自身的相对导入也可能需要更新，服务此时返回的还是旧路径。
local function collect(job, client, edit)
  local function add(uri, edits)
    if #edits == 0 then return end
    local path = vim.uri.to_fname(uri)
    if not workspace(client, path) then return end
    local relative = vim.fs.relpath(job.source, path)
    if relative then
      local target = relative == "." and job.destination
        or vim.fs.joinpath(job.destination, relative)
      uri = vim.uri.from_fname(target)
    end
    -- 同一文件只应用一份修改。记录已打开的引用文件版本，避免覆盖等待期间的新编辑。
    if job.edits[uri] then return end
    local buf = vim.fn.bufnr(path)
    job.edits[uri] = {
      edits = edits,
      encoding = client.offset_encoding,
      tick = not relative
        and buf > 0
        and vim.api.nvim_buf_is_loaded(buf)
        and vim.b[buf].changedtick,
    }
  end

  for _, change in ipairs(edit.documentChanges or {}) do
    if change.textDocument then add(change.textDocument.uri, change.edits) end
  end
  for uri, edits in pairs(edit.changes or {}) do
    add(uri, edits)
  end
end

function M.before(event)
  local from, to = event.source, event.destination
  pending[from] = nil
  local params =
    { files = { { oldUri = vim.uri.from_fname(from), newUri = vim.uri.from_fname(to) } } }
  local job = { source = from, destination = to, params = params, edits = {}, notify = {} }
  local kind = vim.fn.isdirectory(from) == 1 and "folder" or "file"
  for _, client in ipairs(vim.lsp.get_clients()) do
    local ops = vim.tbl_get(client.server_capabilities, "workspace", "fileOperations")
    local relative = ops and workspace(client, from)
    if relative then
      if matches(ops.didRename, from, relative, kind) then table.insert(job.notify, client) end
      if matches(ops.willRename, from, relative, kind) then
        -- 移动文件前最多等每个服务一秒。
        local reply = client:request_sync("workspace/willRenameFiles", params, 1000)
        if not reply or reply.err then
          vim.notify(client.name .. ": could not update imports", vim.log.levels.WARN)
        elseif type(reply.result) == "table" then
          collect(job, client, reply.result)
        end
      end
    end
  end

  -- 文件系统操作失败时没有完成事件，定时释放尚未使用的修改。
  if not next(job.edits) and #job.notify == 0 then return end
  pending[from] = job
  job.timer = vim.defer_fn(function()
    if pending[from] == job then pending[from] = nil end
  end, 30000)
end

function M.after(event)
  local job = pending[event.source]
  if not job or job.destination ~= event.destination then return end
  pending[event.source] = nil
  job.timer:close()

  -- 只更新缓冲区，不自动写盘。把原先未打开的文件也列入文件栏，方便检查和保存。
  for uri, change in pairs(job.edits) do
    local buf = vim.uri.to_buf(uri)
    local stale = change.tick and change.tick ~= vim.b[buf].changedtick
    if stale or not pcall(vim.lsp.util.apply_text_edits, change.edits, buf, change.encoding) then
      vim.notify("Check references in " .. vim.uri.to_fname(uri), vim.log.levels.WARN)
    else
      vim.bo[buf].buflisted = true
    end
  end
  for _, client in ipairs(job.notify) do
    client:notify("workspace/didRenameFiles", job.params)
  end
end

local function unchanged(path, before)
  local after = vim.uv.fs_lstat(path)
  return after
    and after.type == "file"
    and before.dev == after.dev
    and before.ino == after.ino
    and before.size == after.size
    and vim.deep_equal(before.mtime, after.mtime)
end

-- :file 保留缓冲区和撤销树，但下次 :write 会报 E13。让一次空的 BufWriteCmd
-- 确认新路径；acwrite 保证即使自动命令被禁用也不会退回写盘。
local function set_name(buf, path, before)
  vim.cmd("silent keepalt file " .. vim.fn.fnameescape(path))
  if vim.api.nvim_get_current_buf() ~= buf or vim.api.nvim_buf_get_name(buf) ~= path then
    error "Buffer changed"
  end
  -- BufFilePre/Post 可能耗时。文件已被替换时保留 E13，防止下次保存覆盖外部内容。
  if not unchanged(path, before) then error("File changed during buffer rename", 0) end
  -- 新的 ftplugin 也可能接管写入。不能让其他写入处理器（如 *.shada）一起执行。
  for _, cmd in ipairs(vim.api.nvim_get_autocmds { event = "BufWriteCmd" }) do
    local target = cmd.pattern:find "/" and path or vim.fs.basename(path)
    if
      cmd.buf == buf
      or (not cmd.buflocal and vim.fn.match(target, vim.fn.glob2regpat(cmd.pattern)) >= 0)
    then
      error "File uses a custom write handler"
    end
  end

  local id = vim.api.nvim_create_autocmd("BufWriteCmd", { buffer = buf, callback = function() end })
  vim.cmd "noautocmd setlocal buftype=acwrite"
  local ok, err = pcall(vim.cmd.write, { bang = true })
  vim.cmd "noautocmd setlocal buftype="
  vim.api.nvim_del_autocmd(id)
  if not ok then error(err) end
end

local function rename(buf, from, to, before)
  local move = require "languages.rename_noreplace"
  local moved, reason = move(from, to)
  if not moved then return nil, reason end
  -- 原子改名保证不覆盖目标，但不能指定源文件的版本。不要接管或回滚外部替换的文件。
  if not unchanged(to, before) then return nil, "File moved but changed; check " .. to end
  local ok, err = pcall(set_name, buf, to, before)
  if not ok then
    if not unchanged(to, before) then return nil, err .. "\nCheck changed file at " .. to end
    local restored, why = move(to, from)
    if not restored then
      return nil, err .. "\nCould not restore " .. to .. " to " .. from .. ": " .. why
    end
    if vim.api.nvim_buf_is_loaded(buf) then
      local reset, detail = pcall(vim.api.nvim_buf_call, buf, function()
        if vim.api.nvim_buf_get_name(buf) == to then set_name(buf, from, before) end
      end)
      if not reset then return nil, err .. "\nCould not reset buffer: " .. detail end
    end
    return nil, err
  end
  local undo = vim.fn.undofile(from)
  if vim.uv.fs_stat(undo) and not move(undo, vim.fn.undofile(to)) then
    vim.notify("Could not move undo file", vim.log.levels.WARN)
  end
  return true
end

-- 等待用户确认时也可能发生外部修改。即使已经撤销到未修改状态，冲突仍需明确处理。
local function ready(buf, path)
  if vim.api.nvim_get_current_buf() ~= buf or vim.api.nvim_buf_get_name(buf) ~= path then return end
  vim.cmd.checktime { args = { tostring(buf) } }
  if not vim.b[buf].disk_conflict then return true end
  vim.notify(
    "Resolve disk changes first: :write to save edits or :edit! to reload",
    vim.log.levels.WARN
  )
end

-- 只改当前文件的名称。移动目录仍交给 Neo-tree，避免误把输入当成路径。
function M.current()
  local buf = vim.api.nvim_get_current_buf()
  local from = vim.api.nvim_buf_get_name(buf)
  local stat = vim.uv.fs_lstat(from)
  if vim.bo[buf].buftype ~= "" or not stat or stat.type ~= "file" then
    return vim.notify("Open a saved file to rename it", vim.log.levels.WARN)
  end

  local name = vim.fs.basename(from)
  vim.ui.input({ prompt = "Rename file", default = name }, function(value)
    if not value or value == "" or value == name then return end
    if value:find "[%c/\\]" or value == "." or value == ".." then
      return vim.notify("Enter a file name without a directory", vim.log.levels.WARN)
    end
    if vim.api.nvim_get_current_buf() ~= buf or vim.api.nvim_buf_get_name(buf) ~= from then
      return
    end
    -- 保留完整的目录前缀和当前平台的路径分隔符。
    local to = from:sub(1, #from - #name) .. value
    if vim.uv.fs_lstat(to) or vim.fn.bufloaded(to) == 1 then
      return vim.notify("File already exists: " .. value, vim.log.levels.WARN)
    end

    if not ready(buf, from) then return end
    if vim.bo[buf].modified then
      if vim.fn.confirm("Save changes before renaming?", "&Save\n&Cancel", 2) ~= 1 then return end
      if not ready(buf, from) then return end
      local saved, err = pcall(vim.cmd.write)
      if not saved then return vim.notify(tostring(err), vim.log.levels.ERROR) end
    end
    local before = vim.uv.fs_lstat(from)
    if not before or before.type ~= "file" or vim.bo[buf].modified then return end
    local tick = vim.b[buf].changedtick
    local event = { source = from, destination = to }
    M.before(event)
    -- 等待语言服务时磁盘或编辑内容可能变化，不用旧内容覆盖新版本。
    if
      not unchanged(from, before)
      or not vim.api.nvim_buf_is_loaded(buf)
      or vim.api.nvim_buf_get_name(buf) ~= from
      or vim.api.nvim_get_current_buf() ~= buf
      or vim.b[buf].changedtick ~= tick
      or vim.b[buf].disk_conflict
      or vim.bo[buf].modified
      or vim.uv.fs_lstat(to)
      or vim.fn.bufloaded(to) == 1
    then
      return vim.notify("File changed, rename cancelled", vim.log.levels.WARN)
    end
    local ok, err = rename(buf, from, to, before)
    if not ok then return vim.notify("Rename failed: " .. tostring(err), vim.log.levels.ERROR) end
    M.after(event)
    vim.notify("Renamed to " .. value)
  end)
end

return M
