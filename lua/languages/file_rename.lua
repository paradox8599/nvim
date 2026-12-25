-- 在 Neo-tree 移动文件前请求引用修改，成功后才应用到缓冲区。文件操作仍由 Neo-tree 完成。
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
        -- Neo-tree 在回调返回后立即移动文件，最多等每个服务一秒。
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

return M
