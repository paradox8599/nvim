-- 使用 Neovim 原生客户端，服务端只记录消息，不运行外部命令。
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path
local api, lsp = vim.api, vim.lsp
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.opt.hidden = true
vim.opt.undofile = false
vim.opt.swapfile = false
local messages = {}
local initialize
local function server(dispatch)
  local seq, closed = 0, false
  local function record(method, params)
    if params and params.textDocument then
      local key = method:match "/(.*)$"
      messages[key] = messages[key] or {}
      table.insert(messages[key], params)
    end
    return true
  end
  local function close()
    if closed then return end
    closed = true
    dispatch.on_exit(0, 0)
  end
  return {
    request = function(method, params, reply)
      record(method, params)
      local result
      if method == "initialize" then
        result = {
          capabilities = {
            textDocumentSync = {
              openClose = true,
              change = 1,
              willSave = true,
              willSaveWaitUntil = true,
              save = true,
            },
          },
        }
      end
      seq = seq + 1
      if method == "initialize" then
        initialize = function() reply(nil, result) end
      else
        vim.schedule(function() reply(nil, result) end)
      end
      return true, seq
    end,
    notify = function(method, params)
      if method == "exit" then close() end
      return record(method, params)
    end,
    is_closing = function() return closed end,
    terminate = close,
  }
end

local function expect(method, text, uri)
  assert(vim.wait(1000, function() return messages[method] ~= nil end), "Missing " .. method)
  local list = messages[method]
  messages[method] = nil
  assert(#list == 1, "Duplicate " .. method)
  local msg = list[1]
  local doc = msg.textDocument
  assert(doc.uri == (uri or vim.uri.from_buf(0)), method .. ": " .. doc.uri)
  if text then
    local actual = doc.text or msg.contentChanges[1].text
    assert(actual == text .. "\n", vim.inspect(msg))
  end
end

local start = require "languages.start"
lsp.config("test_sync", {
  cmd = server,
  filetypes = { "text" },
  flags = { debounce_text_changes = 0 },
  root_dir = function(buf) start(buf, "test_sync", dir) end,
})
lsp.enable "test_sync"
local a, b = dir .. "/a.txt", dir .. "/b.txt"
vim.fn.writefile({ "one" }, a)
vim.cmd.edit(vim.fn.fnameescape(a))
vim.bo.filetype = "text"
-- 初始化尚未完成时也能关掉服务，编辑后再连接。
local buf = api.nvim_get_current_buf()
assert(vim.wait(1000, function() return initialize ~= nil end))
local client = assert(lsp.get_clients({ bufnr = buf, _uninitialized = true })[1])
lsp.buf_detach_client(buf, client.id)
api.nvim_set_current_line "pending"
lsp.buf_attach_client(buf, client.id)
initialize()
expect("didOpen", "pending")
api.nvim_set_current_line "one"
expect("didChange", "one")

-- 最后一个客户端退出后继续编辑，再连接时仍需同步后续修改。
lsp.buf_detach_client(buf, client.id)
expect "didClose"
api.nvim_set_current_line "two"
lsp.buf_attach_client(buf, client.id)
expect("didOpen", "two")
api.nvim_set_current_line "three"
expect("didChange", "three")

-- 保留缓冲区编号改名，检查所有保存事件和重新读取时的关闭路径。
local old = vim.uri.from_buf(buf)
vim.cmd("silent keepalt file " .. vim.fn.fnameescape(b))
expect("didClose", nil, old)
expect("didOpen", "three")
vim.cmd "silent write!"
for _, method in ipairs { "willSave", "willSaveWaitUntil", "didSave" } do
  expect(method)
end
-- 外部重载走 on_reload，不经缓冲区卸载。
vim.o.autoread = true
vim.fn.writefile({ "three", "from disk" }, b)
vim.cmd.checktime()
expect "didClose"
expect("didOpen", "three\nfrom disk")

-- 目标已打开时 :file 报 E95，原缓冲区应自动恢复同步。
vim.fn.bufload(vim.fn.bufadd(a))
local ok, err = pcall(vim.cmd.file, a)
assert(not ok and err:find "E95:")
expect "didClose"
expect("didOpen", "three\nfrom disk")
api.nvim_set_current_line "four"
expect("didChange", "four\nfrom disk")
client:stop(true)
vim.fn.delete(dir, "rf")
print "LSP document sync OK"
