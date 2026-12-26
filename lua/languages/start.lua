-- Neovim 0.13 会在 on_dir 返回后排队启动。这期间改名或跨项目另存，旧服务仍可能
-- 附着到新路径。把最后一次检查和启动放在同一回调中，兼容异步查找工作区的服务。
local api = vim.api
local documents = require "languages.documents"

-- 同一工作区内的子包可以使用各自版本的工具。:lsp restart 不传 reuse_client，
-- 直接比较待启动的 config.name 和活动的 client.name，因此两者要分开。
local function same_command(client, config)
  return client.config.name == config.name
    and not client:is_stopped()
    and client.root_dir == config.root_dir
end

local function project_command(config, cmd)
  local name, before_init = config.name, config.before_init
  config.name = name .. "@" .. cmd[1]
  config.cmd = cmd
  config.reuse_client = same_command
  config.before_init = function(params, cfg)
    -- 此时客户端已注册，尚未附着。按名查询、禁用和重新选择预设仍使用服务名。
    for _, client in ipairs(vim.lsp.get_clients { name = cfg.name, _uninitialized = true }) do
      if client.config == cfg then client.name = name end
    end
    if before_init then
      before_init(params, cfg)
      -- 进程已经启动。ESLint 的 PnP 回调会改写 cmd，重启仍应使用实际启动命令。
      cfg.cmd = cmd
    end
  end
end

return function(buf, name, root, spec)
  local path, ft = api.nvim_buf_get_name(buf), vim.bo[buf].filetype
  local function current()
    return api.nvim_buf_is_loaded(buf)
      and vim.lsp.is_enabled(name)
      and vim.bo[buf].buftype == ""
      and vim.bo[buf].filetype == ft
      and api.nvim_buf_get_name(buf) == path
  end

  local start = vim.schedule_wrap(function(dir)
    if not current() then return end
    -- 启用其他服务也会重新检查所有文件，避免重复启动或探测版本。
    local clients = vim.lsp.get_clients { bufnr = buf, name = name, _uninitialized = true }
    for _, client in ipairs(clients) do
      if not client:is_stopped() then return end
    end
    local config = vim.deepcopy(vim.lsp.config[name])
    config.root_dir = dir
    if spec and spec.project_bin then
      local cmd = require("languages.node").server(buf, name, spec)
      if not cmd or not current() then return end
      project_command(config, cmd)
    end
    local id = vim.lsp.start(config, { bufnr = buf, reuse_client = config.reuse_client })
    -- 握手中也可能改名或关闭服务。此时原生监听已注册，LspAttach 还没触发。
    if id and documents.watch then documents.watch(buf) end
  end)
  if type(root) == "function" then return root(buf, start) end
  start(root)
end
