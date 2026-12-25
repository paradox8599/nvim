-- 语言相关的编辑操作。沿用原生 grn 和 gra，Space l 下集中放置常用快捷键。
local map = require "lib.map"

map("n", "<leader>lc", "<Cmd>lsp restart<CR>", "Restart LSP clients for this buffer")
map("n", "<leader>li", "<Cmd>checkhealth vim.lsp<CR>", "Show LSP status")

-- 按项目配置手动格式化当前文件。
map("n", "<leader>lf", "<Cmd>Format<CR>", "Format buffer")

-- 重命名光标下的符号及其引用。
map("n", "<leader>lr", function() vim.lsp.buf.rename() end, "Rename symbol")

-- 请求光标位置或选区可用的修复和重构操作。
map({ "n", "x" }, "<leader>la", function() vim.lsp.buf.code_action() end, "Show code actions")

-- 大写 A 只请求文件级操作，如整理导入；不附带当前行诊断，也不自动执行。
local function source_actions()
  vim.lsp.buf.code_action { context = { only = { "source" }, diagnostics = {} } }
end
map("n", { "grA", "<leader>lA" }, source_actions, "Show file-wide code actions")

-- 只使用预设选中的工具；没有预设时沿用原来的按名称排序，选择一个 LSP。
local function formatter(buf, conform)
  local name = (vim.b[buf].language_tools or {}).format
  if name == false then return "Formatting disabled by project" end
  if name then
    local info = conform.get_formatter_info(name, buf)
    if not info.available then
      return name .. " · Formatter unavailable\n" .. info.available_msg, nil, vim.log.levels.WARN
    end
    -- 显示实际运行的命令名，不显示完整安装路径或 Conform 的别名。
    return vim.fs.basename(info.command), { formatters = { name } }
  end

  local clients = vim.lsp.get_clients { bufnr = buf, method = "textDocument/formatting" }
  table.sort(clients, function(a, b) return a.name < b.name end)
  if not clients[1] then return "No formatter available for this file" end
  return clients[1].name, { id = clients[1].id, lsp_format = "prefer", formatters = {} }
end

-- 同一缓冲区只保留最近一次格式化的提示，旧请求结束时不再更新界面。
local feedback = require "ui.feedback"
local formats = {}
local function clear(buf)
  if formats[buf] then feedback.dismiss(formats[buf]) end
  formats[buf] = nil
end
vim.api.nvim_create_autocmd("BufWipeout", {
  callback = function(event) clear(event.buf) end,
})

-- CLI 和 LSP 都由 Conform 回报是否实际应用了修改。保存文件时不触发。
vim.api.nvim_create_user_command("Format", function()
  local buf = vim.api.nvim_get_current_buf()
  clear(buf)
  local conform = require "languages.format"
  local name, opts, level = formatter(buf, conform)
  if not opts then
    formats[buf] = feedback.message(name, level)
    return
  end

  local task = feedback.start(name .. " · Formatting")
  formats[buf] = task
  opts.bufnr, opts.async, opts.quiet = buf, true, true
  conform.format(opts, function(err, changed)
    -- LSP 允许以 null 表示无需修改。Conform 异步调用时会把这种响应转为固定报错。
    if opts.id and err == "No result returned from LSP formatter" then err = nil end
    if err then
      local detail = type(err) == "table" and err.message or tostring(err)
      feedback.finish(task, name .. " · Formatting failed", detail)
    else
      feedback.finish(task, name .. (changed and " · Formatted" or " · No changes"))
    end
  end)
end, { desc = "Format buffer with the selected project tool" })
