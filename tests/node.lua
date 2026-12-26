-- nvim -u NONE -i NONE -n --headless -l tests/node.lua
-- 子进程用同一个脚本响应最小的 LSP 握手，报告实际启动的工具版本。
if arg[1] then
  for line in io.lines() do
    local size = line:match "^Content%-Length: (%d+)"
    if size then
      io.read "*l"
      local request = vim.json.decode(io.read(tonumber(size)))
      if request.method == "exit" then break end
      if request.id then
        local result = request.method == "initialize"
            and { capabilities = vim.empty_dict(), serverInfo = { name = arg[1] } }
          or vim.NIL
        local msg = vim.json.encode { jsonrpc = "2.0", id = request.id, result = result }
        io.write(("Content-Length: %d\r\n\r\n%s"):format(#msg, msg))
        io.flush()
      end
    end
  end
  return
end

vim.opt.runtimepath:prepend(vim.fn.getcwd())
local start = require "languages.start"
local servers = require "languages.servers"
local root = vim.fn.tempname()
vim.env.PATH = root

local function install(package, name, version)
  local dir = root .. "/" .. package .. "/node_modules/.bin"
  vim.fn.mkdir(dir, "p")
  local exe = dir .. "/" .. name
  vim.fn.writefile({
    "#!/bin/sh",
    ('if [ "$1" = --version ]; then echo "Version %s"; exit; fi'):format(version),
    ("exec %s -u NONE -i NONE -n --headless -l %s %s"):format(
      vim.fn.shellescape(vim.v.progpath),
      vim.fn.shellescape(vim.fn.fnamemodify(arg[0], ":p")),
      version
    ),
  }, exe)
  vim.fn.setfperm(exe, "rwx------")
end

local function open(file, name)
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_name(buf, root .. "/" .. file)
  vim.bo[buf].filetype = "typescript"
  start(buf, name, root, servers[name])
  return buf
end

local function client(buf, name, previous)
  local clients
  assert(
    vim.wait(3000, function()
      clients = vim.lsp.get_clients { bufnr = buf, name = name }
      return #clients == 1 and clients[1].id ~= previous
    end),
    "expected one " .. name .. " for " .. vim.api.nvim_buf_get_name(buf)
  )
  assert(clients[1].root_dir == root)
  return clients[1]
end

local function test()
  vim.fn.mkdir(root .. "/.git", "p")
  -- 手动调用预设启动入口，避免 FileType 自动启动同名服务。
  vim.lsp.config("tsc", { filetypes = { "unused" }, cmd = { "tsc" } })
  vim.lsp.enable "tsc"
  install("a", "tsc", "7.0.1")
  install("b", "tsc", "7.0.2")
  local a, b = open("a/a.ts", "tsc"), open("b/b.ts", "tsc")
  local first, second = client(a, "tsc"), client(b, "tsc")
  assert(first.server_info.name == "7.0.1" and second.server_info.name == "7.0.2")
  vim.api.nvim_set_current_buf(b)
  vim.cmd "lsp restart"
  local restarted = client(b, "tsc", second.id)
  assert(restarted.server_info.name == "7.0.2", "restart reused another package's tsc")
  assert(client(a, "tsc").id == first.id)
  assert(client(open("b/c.ts", "tsc"), "tsc").id == restarted.id)
  vim.cmd "lsp restart tsc"
  assert(client(a, "tsc", first.id).server_info.name == "7.0.1")
  assert(client(b, "tsc", restarted.id).server_info.name == "7.0.2")

  install("a", servers.eslint.cmd, "eslint")
  vim.fn.writefile({}, root .. "/.pnp.cjs")
  local initialized = 0
  vim.lsp.config("eslint", {
    filetypes = { "unused" },
    cmd = { servers.eslint.cmd },
    -- 模拟上游在进程已启动后为 Yarn PnP 改写命令。
    before_init = function(_, config)
      if vim.uv.fs_stat(config.root_dir .. "/.pnp.cjs") then
        initialized = initialized + 1
        config.cmd = vim.list_extend({ "yarn", "exec" }, config.cmd)
      end
    end,
  })
  vim.lsp.enable "eslint"
  local lint = open("a/d.ts", "eslint")
  local eslint = client(lint, "eslint")
  assert(client(open("a/e.ts", "eslint"), "eslint").id == eslint.id, "duplicate ESLint")
  vim.api.nvim_set_current_buf(lint)
  vim.cmd "lsp restart"
  assert(client(lint, "eslint", eslint.id).server_info.name == "eslint")
  assert(initialized == 2)
end

local ok, err = xpcall(test, debug.traceback)
for _, c in ipairs(vim.lsp.get_clients { _uninitialized = true }) do
  c:stop(true)
end
vim.fn.delete(root, "rf")
assert(ok, err)
print "Node LSP tests passed"
