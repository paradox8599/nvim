-- 将同一语言服务并发上报的工作合并到一行，最后一个任务结束后再收起。
local feedback = require "ui.feedback"
local active = {}

vim.api.nvim_create_autocmd("LspProgress", {
  callback = function(event)
    local id, params = event.data.client_id, event.data.params
    local value = params.value
    if type(value) ~= "table" or not value.kind then return end
    local client = vim.lsp.get_client_by_id(id)
    if not client then return end
    local state = active[id]
    if not state then
      if value.kind == "end" then return end
      state = { tasks = {}, notice = feedback.start(client.name) }
      active[id] = state
    end

    -- 用 token 区分并发任务；不提供百分比的服务只显示任务描述和转轮。
    if value.kind == "end" then
      state.tasks[params.token] = nil
    else
      state.tasks[params.token] = value
    end
    local _, current = next(state.tasks)
    if current then
      local title = current.title or current.message or "Working"
      local percent = current.percentage and (" " .. current.percentage .. "%") or ""
      state.notice.text = client.name .. " · " .. title .. percent
    else
      -- 忽略瞬间完成的后台任务，避免打字时反复提示。
      active[id] = nil
      local done = client.name .. " · " .. (value.title or "Done")
      feedback.finish(state.notice, state.notice.id and done)
    end
  end,
})

-- 服务器意外退出时不一定会上报结束。其他缓冲区还在使用它时继续显示进度。
vim.api.nvim_create_autocmd("LspDetach", {
  callback = function(event)
    local id = event.data.client_id
    local client = vim.lsp.get_client_by_id(id)
    if active[id] and (not client or vim.tbl_count(client.attached_buffers) <= 1) then
      feedback.finish(active[id].notice)
      active[id] = nil
    end
  end,
})
