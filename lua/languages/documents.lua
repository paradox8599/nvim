-- :file 和 :saveas 保留缓冲区编号，语言服务按文档 URI 区分文件。
local api, lsp = vim.api, vim.lsp
local pending = {}
local M = {}

-- Neovim 0.13.0 的 buf_attach 缓存了监听状态和初次打开时的 URI。
-- 保留原生增量同步、保存和重载处理；只校正该版本的两个闭包变量。
local version = vim.version()
if version.major == 0 and version.minor == 13 and version.patch == 0 then
  local function upvalue(fn, key)
    if type(fn) ~= "function" then return end
    for i = 1, debug.getinfo(fn, "u").nups do
      local name, value = debug.getupvalue(fn, i)
      if name == key then return value, i end
    end
  end

  -- 最后一个客户端断开后，第一次编辑会使原生 on_lines 返回 true。
  -- 此时不触发 on_detach，需同步清掉标记，让下次连接重新注册监听。
  local attached = upvalue(upvalue(lsp.buf_attach_client, "buf_attach"), "attached_buffers")
  local watching = {}
  function M.watch(buf)
    if watching[buf] or type(attached) ~= "table" or not attached[buf] then return end
    watching[buf] = api.nvim_buf_attach(buf, false, {
      on_lines = function(_, _, tick)
        if lsp.util.buf_versions[buf] == tick then return end
        if #lsp.get_clients { bufnr = buf, _uninitialized = true } > 0 then return end
        attached[buf], watching[buf], lsp.util.buf_versions[buf] = nil, nil, nil
        return true
      end,
      on_detach = function() watching[buf] = nil end,
    })
  end

  api.nvim_create_autocmd("LspAttach", {
    callback = function(event) M.watch(event.buf) end,
  })

  -- BufWritePre 与 on_reload 共享同一个 uri。只改本缓冲区的原生回调。
  api.nvim_create_autocmd("BufFilePost", {
    callback = function(event)
      local buf = event.buf
      for _, cmd in ipairs(api.nvim_get_autocmds { buf = buf, event = "BufWritePre" }) do
        if cmd.group_name == ("nvim.lsp.b_%d_save"):format(buf) then
          local _, index = upvalue(cmd.callback, "uri")
          if index then debug.setupvalue(cmd.callback, index, vim.uri.from_buf(buf)) end
        end
      end
    end,
  })
end

-- 在旧路径下发送 didClose，避免原服务先收到新工作区的文档。
api.nvim_create_autocmd("BufFilePre", {
  nested = true,
  callback = function(event)
    local buf = event.buf
    if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" then return end
    local clients = {}
    for _, client in ipairs(lsp.get_clients { bufnr = buf, _uninitialized = true }) do
      if lsp.is_enabled(client.name) then table.insert(clients, client) end
    end
    if #clients == 0 then return end
    local path, ft = api.nvim_buf_get_name(buf), vim.bo[buf].filetype
    pending[buf] = clients
    -- E95 等失败路径没有 BufFilePost。只恢复本次断开且仍适用的连接。
    vim.schedule(function()
      if pending[buf] ~= clients then return end
      pending[buf] = nil
      if
        not api.nvim_buf_is_loaded(buf)
        or api.nvim_buf_get_name(buf) ~= path
        or vim.bo[buf].filetype ~= ft
      then
        return
      end
      for _, client in ipairs(clients) do
        if lsp.is_enabled(client.name) and not client:is_stopped() then
          lsp.buf_attach_client(buf, client.id)
        end
      end
    end)
    for _, client in ipairs(clients) do
      lsp.buf_detach_client(buf, client.id)
    end
  end,
})

-- 同类型也要重选预设和项目根目录。未知类型置空，让 FileType 撤销旧 ftplugin。
api.nvim_create_autocmd("BufFilePost", {
  nested = true,
  callback = function(event)
    local buf = event.buf
    pending[buf] = nil
    if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" then return end
    local path = api.nvim_buf_get_name(buf)
    if path == "" or path:find "://" then return end
    local ft, detect = vim.filetype.match { buf = buf }
    if detect then detect(buf) end
    vim.bo[buf].filetype = ft or ""
  end,
})

return M
