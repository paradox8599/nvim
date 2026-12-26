-- 手动检查 Markdown 链接。只运行一次 rumdl，不启动常驻服务或顺带检查排版。
local api = vim.api
local feedback = require "ui.feedback"
local ns = api.nvim_create_namespace "markdown-links"
local group = api.nvim_create_augroup("MarkdownLinks", {})
local running = {}

-- rumdl 的行列从 1 开始，列按字符计；Neovim 诊断使用从 0 开始的字节列。
local function diagnostics(lines, issues)
  local result = {}
  for _, issue in ipairs(issues) do
    -- 回车还支持 #L42 形式的源码行号，rumdl 只将它视为标题。
    local line = issue.message:match "^Link anchor '#L(%d+)'"
    if not line or tonumber(line) < 1 or tonumber(line) > #lines then
      table.insert(result, {
        lnum = issue.line - 1,
        col = vim.str_byteindex(lines[issue.line], "utf-32", issue.column - 1, false),
        severity = vim.diagnostic.severity.WARN,
        source = "rumdl",
        code = issue.rule,
        message = issue.message,
      })
    end
  end
  return result
end

local function check(buf, path)
  local tick = api.nvim_buf_get_changedtick(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local task = feedback.start "rumdl · Checking links"
  running[buf] = task
  -- 当前文档使用未保存的内容，其他文件从磁盘读取。仓库根目录以内允许跨目录检查锚点。
  local cmd = {
    "rumdl",
    "check",
    "--no-cache",
    "--no-config",
    "--enable",
    "MD051,MD052,MD057",
    "--output-format",
    "json",
    "--stdin",
    "--stdin-filename",
    path,
  }
  local opts = {
    cwd = vim.fs.root(path, ".git") or vim.fs.dirname(path),
    stdin = table.concat(lines, "\n") .. "\n",
    text = true,
  }
  local function finish(out)
    running[buf] = nil
    if
      not api.nvim_buf_is_loaded(buf)
      or vim.bo[buf].filetype ~= "markdown"
      or api.nvim_buf_get_changedtick(buf) ~= tick
      or api.nvim_buf_get_name(buf) ~= path
    then
      return feedback.dismiss(task)
    end
    -- 退出码 1 表示发现问题，执行出错和空结果分开处理。
    local ok, issues = pcall(vim.json.decode, out.stdout)
    if out.code > 1 or not ok or type(issues) ~= "table" then
      return feedback.finish(task, "rumdl · Link check failed", out.stderr or out.stdout)
    end
    local items = diagnostics(lines, issues)
    api.nvim_clear_autocmds { group = group, buffer = buf }
    vim.diagnostic.set(ns, buf, items)
    if #items == 0 then return feedback.finish(task, "rumdl · No broken links found") end
    -- 仅在有问题的文档中监听下一次修改，不影响其他诊断来源。
    api.nvim_create_autocmd(
      { "TextChanged", "TextChangedI", "TextChangedP", "FileType", "BufUnload" },
      {
        group = group,
        buffer = buf,
        once = true,
        callback = function() vim.diagnostic.reset(ns, buf) end,
      }
    )
    feedback.dismiss(task)
    vim.notify(
      ("rumdl · %d link issue%s"):format(#items, #items == 1 and "" or "s"),
      vim.log.levels.WARN
    )
  end
  local ok, err = pcall(vim.system, cmd, opts, vim.schedule_wrap(finish))
  if not ok then
    running[buf] = nil
    feedback.finish(task, "rumdl · Link check failed", tostring(err))
  end
end

return function()
  local buf = api.nvim_get_current_buf()
  local path = api.nvim_buf_get_name(buf)
  if path == "" or path:find "://" then return vim.notify "Open a local Markdown file first" end
  if running[buf] then return end
  -- 使用其他格式化器的项目也能按需安装 rumdl，不改变格式化选择。
  local manager = require "languages.manager"
  if vim.fn.executable "rumdl" == 1 then return check(buf, path) end
  -- 等待安装时合并同一文档的重复按键。失败后再次按键可重试。
  running[buf] = true
  manager.install("rumdl", function(ok)
    running[buf] = nil
    if
      ok
      and api.nvim_buf_is_loaded(buf)
      and vim.bo[buf].filetype == "markdown"
      and api.nvim_buf_get_name(buf) == path
    then
      check(buf, path)
    end
  end, { retry = true })
end
