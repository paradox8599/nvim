-- 标题、任务和链接共用的按需项目搜索。Git 仓库外只查文档所在目录及其子目录。
local api, fs = vim.api, vim.fs
local feedback = require "ui.feedback"
local M = {}

function M.root()
  -- 与下方已打开文档的路径保持一致，避免 /var 和 /private/var 等别名漏配。
  local dir = fs.dirname(api.nvim_buf_get_name(0))
  return fs.root(dir, ".git") or dir
end

-- 只比较已解析的实际路径；文件名中的 $HOME 等是字面量。
function M.contains(root, file)
  local base = fs.normalize(root, { plain = true })
  return vim.startswith(fs.normalize(file, { plain = true }), fs.joinpath(base, "/"))
end

-- 已打开的文档使用缓冲区内容，其他文档直接读取，不打开窗口或触发语言服务。
function M.read(path, buf)
  local lines = buf and api.nvim_buf_get_lines(buf, 0, -1, false) or vim.fn.readfile(path)
  return table.concat(lines, "\n") .. "\n"
end

-- 只解析 Markdown 行内语法，忽略代码示例。包含普通链接、图片和引用式链接的定义。
local parser_opts = {
  injections = {
    markdown = '([(inline) (pipe_table_cell)] @injection.content (#set! injection.language "markdown_inline"))',
    markdown_inline = "",
  },
}
function M.parse(text)
  local parser = vim.treesitter.get_string_parser(text, "markdown", parser_opts)
  parser:parse(true)
  return parser
end

-- rg 按字面量筛候选文件，遵守忽略规则。文件名以 NUL 分隔，支持空格和中文。
local function files_for(needle, ready, check_saved)
  local source = api.nvim_get_current_buf()
  if api.nvim_buf_get_name(source) == "" or vim.bo.buftype ~= "" then
    return vim.notify "Open a local Markdown file first"
  end
  if vim.fn.executable "rg" == 0 then
    return vim.notify("Project search requires ripgrep", vim.log.levels.WARN)
  end
  local root = M.root()
  local task = feedback.start "Scanning Markdown files"
  local cmd = {
    "rg",
    "--no-config",
    "-0",
    "--hidden",
    "-g",
    "!.git",
    "--type-add",
    "markdown:*.MD",
    "-t",
    "markdown",
  }
  local function failed(err) feedback.finish(task, "Markdown scan failed", tostring(err)) end
  local function search(args, callback)
    local function collect(out)
      if api.nvim_get_current_buf() ~= source then return feedback.dismiss(task) end
      if out.code ~= 0 and out.code ~= 1 then return failed(out.stderr) end
      local files = {}
      for file in vim.gsplit(out.stdout, "\0", { plain = true, trimempty = true }) do
        files[fs.normalize(fs.joinpath(root, file), { plain = true })] = false
      end
      callback(files)
    end
    local argv = vim.list_extend(vim.list_extend({}, cmd), args)
    local ok, err = pcall(vim.system, argv, { cwd = root }, vim.schedule_wrap(collect))
    if not ok then failed(err) end
  end

  -- 标题还包括下划线式标题，不能只筛含 # 的文件。
  search(needle and { "-lF", "--", needle, "." } or { "--files", "." }, function(files)
    local missing = {}
    for _, buf in ipairs(api.nvim_list_bufs()) do
      if
        api.nvim_buf_is_loaded(buf)
        and vim.bo[buf].filetype == "markdown"
        and vim.bo[buf].buftype == ""
      then
        local path = api.nvim_buf_get_name(buf)
        if files[path] ~= nil then
          files[path] = buf
        elseif path ~= "" and (check_saved or vim.bo[buf].modified) and fs.relpath(root, path) then
          local _, _, code = vim.uv.fs_lstat(path)
          if code == "ENOENT" then
            -- 新文档还没有磁盘条目，仅使用内存内容，改名时仍要求先保存。
            files[path] = buf
          else
            missing[path] = buf
          end
        end
      end
    end
    local function merge(allowed)
      local skipped = {}
      for path, buf in pairs(missing) do
        if allowed[path] ~= nil then
          files[path] = buf
        else
          table.insert(skipped, path)
        end
      end
      local paths = vim.tbl_keys(files)
      table.sort(paths)
      ready(root, paths, files, task, skipped)
    end
    -- 内容筛选可能漏掉只在内存里新增的匹配。只有需要时才询问 rg 哪些文件允许扫描。
    if needle and next(missing) then return search({ "--files", "." }, merge) end
    merge(files)
  end)
end

-- 标题和反向链接分批送给 Picker，输入时可以先筛已有结果；关闭后停止解析。
function M.pick(title, needle, collect)
  files_for(needle, function(root, paths, files, task)
    feedback.dismiss(task)
    require("plugins.snacks").picker.pick("markdown_project", {
      title = title,
      cwd = root,
      format = "file",
      win = { preview = { wo = { foldenable = false, wrap = true } } },
      finder = function(_, ctx)
        return function(emit)
          local i = 1
          while i <= #paths do
            local items = ctx.async:schedule(function()
              local start, batch = vim.uv.hrtime(), {}
              repeat
                local path = paths[i]
                local buf = files[path] or nil
                local text = M.read(path, buf)
                collect({ path = path, buf = buf, text = text }, batch)
                i = i + 1
              until i > #paths or vim.uv.hrtime() - start > 8000000
              return batch
            end)
            for _, item in ipairs(items) do
              -- 只匹配显示的项目相对路径，避免仓库名命中所有结果。
              item.text = item.text .. " " .. (fs.relpath(root, item.file) or item.file)
              emit(item)
            end
          end
        end
      end,
    })
  end)
end

-- 完整扫描结束后才执行后续操作，切到别的文档后不弹出旧的结果。
function M.scan(needle, visit, finish, check_saved)
  local source = api.nvim_get_current_buf()
  files_for(needle, function(root, paths, files, task, skipped)
    local i = 1
    local function batch()
      if api.nvim_get_current_buf() ~= source then return feedback.dismiss(task) end
      local start = vim.uv.hrtime()
      while i <= #paths do
        local path = paths[i]
        local buf = files[path] or nil
        local ok, err = pcall(function()
          -- 确认期间即使只改了 BOM 或末尾换行，规范化后的正文也可能完全相同。
          local original = check_saved and vim.uv.fs_lstat(path) or nil
          local text = M.read(path, buf)
          if text:find(needle, 1, true) then
            visit { path = path, buf = buf, text = text, original = original }
          end
          -- 改名时也检查磁盘版本，防止未保存的删除操作或外部修改掩盖旧引用。
          if check_saved and buf and vim.fn.filereadable(path) == 1 then
            local disk = M.read(path)
            if disk ~= text and disk:find(needle, 1, true) then
              visit { path = path, buf = buf, text = disk, stale = true }
            end
          end
        end)
        if not ok then
          feedback.dismiss(task)
          return vim.notify(tostring(err), vim.log.levels.ERROR)
        end
        i = i + 1
        if vim.uv.hrtime() - start > 8000000 then return vim.schedule(batch) end
      end
      feedback.dismiss(task)
      finish(root, skipped)
    end
    batch()
  end, check_saved)
end

return M
