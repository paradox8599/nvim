-- 代码导航。按语言服务能力启用引用高亮和 Picker 跳转。
local map = require "lib.map"

-- Picker 默认记录标签栈，跳转后可用 Ctrl-T 返回。
local function jump(method, source, desc)
  return {
    method = "textDocument/" .. method,
    run = function() require("plugins.snacks").picker.pick(source) end,
    desc = desc,
  }
end

-- 在当前文件的高亮引用之间跳转，支持 2]] 等次数前缀。
local highlight = "textDocument/documentHighlight"
local function reference(step, desc)
  return {
    method = highlight,
    run = function() require("plugins.snacks").words.jump(step * vim.v.count1) end,
    desc = desc,
  }
end

local jumps = {
  -- 替代原生的前后章节跳转，仅在普通模式生效。
  ["[["] = reference(-1, "Previous reference"),
  ["]]"] = reference(1, "Next reference"),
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

    -- 首次连接支持引用高亮的服务时启用 Words，重复启用不会增加监听。
    local references = supports(highlight)
    if references then require("plugins.snacks").words.enable() end

    -- 只接管 [[ 和 ]] 已有的局部映射（如 Python 的顶层定义跳转），服务断开后恢复。
    local existing = {}
    for _, key in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
      existing[key.lhs] = key
    end
    local saved = vim.b[buf].reference_maps or {}
    for lhs, action in pairs(jumps) do
      local supported = supports(action.method)
      local key = existing[lhs]
      local owned = key and key.callback == action.run
      if supported and not owned and (not key or action.method == highlight) then
        if key then
          saved[lhs] = key
          vim.b[buf].reference_maps = saved
        end
        map("n", lhs, action.run, action.desc, buf)
      elseif not supported and owned then
        vim.keymap.del("n", lhs, { buf = buf })
        if saved[lhs] then
          vim.api.nvim_buf_call(buf, function() vim.fn.mapset("n", false, saved[lhs]) end)
        end
      end
    end
    if not references then vim.b[buf].reference_maps = nil end
  end,
})
