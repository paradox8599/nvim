-- 右下角的单行反馈。命令、搜索和确认对话框仍由内置 UI2 处理。
local M = {}
local levels = vim.log.levels
local native = vim.notify

-- 只用第一行计算浮窗宽度，历史里保留完整消息。
local function summary(buf, item, ctx)
  local line = vim.trim(item.msg):match "[^\r\n]+" or ""
  ctx.notifier.styles.minimal(buf, vim.tbl_extend("force", item, { msg = line }), ctx)
end

-- 首条通知到来时才加载 Snacks。无界面时保留原生输出，便于排查脚本错误。
local function notify(msg, level, opts)
  if vim.in_fast_event() then
    vim.schedule(function() notify(msg, level, opts) end)
    return
  end
  if #vim.api.nvim_list_uis() == 0 then return native(msg, level, opts) end

  -- 警告和错误多停留几秒，尊重调用方指定的显示设置。
  local timeout = (level == levels.WARN or level == levels.ERROR) and 5000 or nil
  local style = msg:find "\n" and summary or nil
  opts = vim.tbl_extend("keep", opts or {}, { timeout = timeout, style = style })
  return require("plugins.snacks").notifier.notify(msg, level, opts)
end
vim.notify = notify

-- 按键确认共用一行，不堆叠、不写入通知历史。
function M.brief(text)
  if M.replaying or vim.fn.reg_executing() ~= "" then return end
  notify(text, levels.INFO, { id = "operation", timeout = 1100, history = false })
end

vim.api.nvim_create_autocmd("RecordingLeave", {
  callback = function() M.brief("Recorded @" .. vim.v.event.regname) end,
})
-- MarkSet 也会在插件和宏设置标记时触发，只确认用户直接输入的 m 命令。
vim.api.nvim_create_autocmd("CmdAtom", {
  pattern = "normal",
  callback = function(e)
    local d = e.data
    if d.cmd == "m" and d.keys == d.lhs and (d.cmdarg or ""):match "^%a$" then
      M.brief("Mark " .. d.cmdarg .. " set")
    end
  end,
})

-- 无需等待的结果也可以在下次操作时收起。
function M.message(text, level) return { id = notify(text, level), done = true } end

-- 短任务只显示结果。较慢的任务复用通知器的刷新周期，原地更新文字和转轮。
function M.start(text)
  local task = { text = text }
  vim.defer_fn(function()
    if task.done or #vim.api.nvim_list_uis() == 0 then return end
    local snacks = require "plugins.snacks"
    task.id = snacks.notifier.notify(task.text, levels.INFO, {
      timeout = false,
      history = false,
      opts = function(item)
        item.msg = task.text
        item.icon = " " .. snacks.util.spinner()
      end,
    })
  end, 150)
  return task
end

-- 收起进度或上次的结果，不删除历史。
function M.dismiss(task)
  task.done = true
  if task.id then require("plugins.snacks").notifier.hide(task.id) end
end

-- 结束时替换进度行。完整错误可在 Space fn 回看。
function M.finish(task, text, err)
  if task.done then return end
  if not text then return M.dismiss(task) end
  task.done = true
  if err then
    task.id = notify(text .. "\n" .. err, levels.ERROR, { id = task.id })
  else
    task.id =
      notify(text, levels.INFO, { id = task.id, icon = " ✓", hl = { icon = "DiagnosticOk" } })
  end
end

return M
