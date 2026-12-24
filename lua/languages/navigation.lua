-- 代码跳转。首次使用时加载 Picker，单个结果直接跳转，多个结果可筛选和预览。
local map = require "lib.map"

-- Picker 默认记录标签栈，跳转后可用 Ctrl-T 返回。
local function jump(method, source, desc)
  return {
    method = "textDocument/" .. method,
    pick = function() require("plugins.snacks").picker.pick(source) end,
    desc = desc,
  }
end

local jumps = {
  -- 沿用旧配置：跳到定义或声明，替代原生的局部、全局声明文本搜索。
  gd = jump("definition", "lsp_definitions", "Go to definition"),
  gD = jump("declaration", "lsp_declarations", "Go to declaration"),
  -- 沿用 Neovim 的按键，分别查找引用、实现和类型定义。
  grr = jump("references", "lsp_references", "Find references"),
  gri = jump("implementation", "lsp_implementations", "Go to implementation"),
  grt = jump("typeDefinition", "lsp_type_definitions", "Go to type definition"),
}

vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
  callback = function(event)
    local buf = event.buf
    -- LspDetach 在断开前触发，排除即将离开的服务，保留其他服务仍支持的跳转。
    local clients = vim.lsp.get_clients { bufnr = buf }
    local leaving = event.event == "LspDetach" and event.data.client_id
    local function supports(method)
      for _, client in ipairs(clients) do
        if client.id ~= leaving and client:supports_method(method, buf) then return true end
      end
      return false
    end

    -- 只管理自己的缓冲区映射，移除后原生按键自然恢复。
    local existing = {}
    for _, key in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
      existing[key.lhs] = key
    end
    for lhs, action in pairs(jumps) do
      local supported = supports(action.method)
      local key = existing[lhs]
      if supported and not key then
        map("n", lhs, action.pick, action.desc, buf)
      elseif not supported and key and key.callback == action.pick then
        vim.keymap.del("n", lhs, { buf = buf })
      end
    end
  end,
})
