-- Inlay Hints：整个会话共用开关和显示范围，默认只显示各窗口光标所在行。
local api = vim.api
local map = require "lib.map"
local M = { enabled = true }
local full = false
local method = "textDocument/inlayHint"
local group = api.nvim_create_augroup("line_hints", { clear = true })
local lines = {}

-- 取消旧请求并清除提示。只有同一窗口继续显示当前文件时才复用计时器。
local function clear(win, keep_timer)
  local state = lines[win]
  if not state then return end
  lines[win] = nil
  if not keep_timer then state.timer:close() end
  -- 仍在计时的行尚未请求提示，无需清理缓冲区。
  if not state.cancel then return end
  state.cancel()
  if api.nvim_buf_is_loaded(state.buf) then
    api.nvim_buf_clear_namespace(state.buf, state.ns, 0, -1)
  end
end

-- 语言服务可以返回纯文本或分段标签。按服务使用的字符编码换算字节列。
function M.render(buf, ns, client, hint, format)
  local row = hint.position.line
  local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not line then return end
  local col = vim.str_byteindex(line, client.offset_encoding, hint.position.character, false)
  local text, hl = hint.label, "LspInlayHint"
  if type(text) == "table" then
    text = table.concat(vim.tbl_map(function(part) return part.value end, text))
  end
  if format then
    text, hl, col = format(buf, line, col, text)
    if not text then return end
  end
  if hint.paddingLeft then text = " " .. text end
  if hint.paddingRight then text = text .. " " end
  api.nvim_buf_set_extmark(buf, ns, row, col, {
    virt_text_pos = "inline",
    virt_text = { { text, hl } },
  })
end

-- 计时结束时回调可能已排入主循环。发起请求和收到结果时都要核对当前行和文件版本。
local function request(win, state)
  local buf, row, tick = state.buf, state.row, state.tick
  if lines[win] ~= state or not api.nvim_buf_is_loaded(buf) then return end
  if api.nvim_buf_get_changedtick(buf) ~= tick then return end
  local _, cancel = vim.lsp.buf_request(buf, method, {
    textDocument = vim.lsp.util.make_text_document_params(buf),
    range = { start = { line = row, character = 0 }, ["end"] = { line = row + 1, character = 0 } },
  }, function(err, hints, ctx)
    if err or not hints or lines[win] ~= state then return end
    if not api.nvim_buf_is_loaded(buf) or api.nvim_buf_get_changedtick(buf) ~= tick then return end
    local client = vim.lsp.get_client_by_id(ctx.client_id)
    if not client then return end
    for _, hint in ipairs(hints) do
      if hint.position.line == row then M.render(buf, state.ns, client, hint) end
    end
  end)
  state.cancel = cancel
end

-- 同行移动不重复查询。快速换行或连续输入时，只请求停留 100 毫秒后的那一行。
local function update(win)
  local buf = api.nvim_win_get_buf(win)
  local row = api.nvim_win_get_cursor(win)[1] - 1
  local tick = api.nvim_buf_get_changedtick(buf)
  local last = lines[win]
  local same_buf = last and last.buf == buf
  if same_buf and last.row == row and last.tick == tick then return end
  clear(win, same_buf)
  local ns = last and last.ns
  if not same_buf then
    if #vim.lsp.get_clients { bufnr = buf, method = method } == 0 then return end
    -- 同一文件分屏时，每个窗口只看到自己光标所在行的提示。
    ns = api.nvim_create_namespace("line_hints:" .. win)
    api.nvim__ns_set(ns, { wins = { win } })
  end
  -- start 会重置尚未到期的计时器；每次仍用独立的状态区分过期回调。
  local timer = same_buf and last.timer or assert(vim.uv.new_timer())
  local state = { buf = buf, row = row, tick = tick, ns = ns, timer = timer }
  lines[win] = state
  vim.uv.update_time()
  timer:start(100, 0, vim.schedule_wrap(function() request(win, state) end))
end

-- 只有当前行模式需要监听光标，切换范围或关闭时解除监听。
local function watch()
  api.nvim_clear_autocmds { group = group }
  for win in pairs(lines) do
    clear(win)
  end
  if not M.enabled or full then return end

  -- 只在切换窗口、文件或语言服务时检查能力，普通移动跳过不支持提示的窗口。
  api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, {
    group = group,
    callback = function() update(api.nvim_get_current_win()) end,
  })
  api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
    group = group,
    callback = function()
      local win = api.nvim_get_current_win()
      if lines[win] then update(win) end
    end,
  })
  api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(event) clear(tonumber(event.match)) end,
  })
  -- 编辑时同步更新显示同一缓冲区的其他分屏。
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
    group = group,
    callback = function(event)
      for win, state in pairs(lines) do
        if state.buf == event.buf then update(win) end
      end
    end,
  })
  -- 断开事件触发时服务仍在列表中，等它退出后再检查。
  api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
    group = group,
    callback = function(event)
      vim.schedule(function()
        if not M.enabled or full or not api.nvim_buf_is_loaded(event.buf) then return end
        for _, win in ipairs(vim.fn.win_findbuf(event.buf)) do
          clear(win)
          update(win)
        end
      end)
    end,
  })
  for _, win in ipairs(api.nvim_list_wins()) do
    update(win)
  end
end
watch()

-- 原生开关只用于全文件模式，启动时无需提前初始化 LSP。
local function apply()
  vim.lsp.inlay_hint.enable(M.enabled and full)
  watch()
end

-- 小写 h 只切换显示范围，不改变全局开关。
map("n", "<leader>uh", function()
  full = not full
  if M.enabled then apply() end
  vim.notify("Inlay hint scope: " .. (full and "entire file" or "current line"))
end, "Toggle inlay hints: current line or full file")

-- 大写 H 全局开关，再次开启时沿用上次的显示范围。
map("n", "<leader>uH", function()
  M.enabled = not M.enabled
  apply()
  if M.on_toggle then M.on_toggle() end
  local status = M.enabled and "on" or "off"
  vim.notify("Inlay hints: " .. status)
end, "Toggle inlay hints globally")

return M
