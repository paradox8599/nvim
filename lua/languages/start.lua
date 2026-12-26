-- Neovim 0.13 会在 on_dir 返回后排队启动。这期间改名或跨项目另存，旧服务仍可能
-- 附着到新路径。把最后一次检查和启动放在同一回调中，兼容异步查找工作区的服务。
local api = vim.api
local documents = require "languages.documents"

return function(buf, name, root, spec)
  local path, ft = api.nvim_buf_get_name(buf), vim.bo[buf].filetype
  local function current()
    return api.nvim_buf_is_loaded(buf)
      and vim.lsp.is_enabled(name)
      and vim.bo[buf].buftype == ""
      and vim.bo[buf].filetype == ft
      and api.nvim_buf_get_name(buf) == path
  end

  local function launch(dir, cmd)
    local config = vim.deepcopy(vim.lsp.config[name])
    config.root_dir = dir
    if spec and spec.project_bin then
      if not cmd then return end
      config.cmd = cmd
      -- ESLint 的 PnP 回调会在进程启动后改写命令。重启时仍用原命令。
      local init = config.before_init
      if name == "eslint" and init then
        config.before_init = function(params, cfg)
          init(params, cfg)
          cfg.cmd = cmd
        end
      end
    end
    local id = vim.lsp.start(config, { bufnr = buf, reuse_client = config.reuse_client })
    -- 握手中也可能改名或关闭服务。此时原生监听已注册，LspAttach 还没触发。
    if id and documents.watch then documents.watch(buf) end
  end

  local start = vim.schedule_wrap(function(dir)
    if not current() then return end
    -- 启用其他服务也会重新检查所有文件，避免重复启动或探测版本。
    local clients = vim.lsp.get_clients { bufnr = buf, name = name, _uninitialized = true }
    for _, client in ipairs(clients) do
      if not client:is_stopped() then return end
    end
    if not spec or not spec.project_bin then return launch(dir) end
    local node = require "languages.node"
    if name == "tsc" then
      return node.typescript(buf, dir, function(cmd)
        if cmd and current() then launch(dir, cmd) end
      end)
    end
    launch(dir, node.server(dir, name, spec))
  end)
  if type(root) == "function" then return root(buf, start) end
  start(root)
end
