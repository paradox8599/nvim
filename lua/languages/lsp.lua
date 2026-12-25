-- 按文件限制语言服务器，沿用 nvim-lspconfig 的启动参数和工作区识别。

local servers = require "languages.servers"
local node = require "languages.node"

-- 向服务声明支持文件改名前的引用更新请求和改名后的通知，移动文件也使用同一协议。
vim.lsp.config("*", {
  capabilities = { workspace = { fileOperations = { willRename = true, didRename = true } } },
})

-- 仅编辑这套配置时让 LuaLS 识别 Neovim API，普通 Lua 项目不加载编辑器运行库。
vim.lsp.config("lua_ls", {
  before_init = function(_, config)
    if config.root_dir ~= vim.fn.stdpath "config" then return end
    -- 读取侧栏和格式化器的类型定义，无需先启动这两个插件。
    local library =
      vim.fn.globpath(vim.o.packpath, "pack/*/opt/{neo-tree.nvim,conform.nvim}/lua", false, true)
    table.insert(library, vim.env.VIMRUNTIME .. "/lua")
    config.settings = vim.tbl_deep_extend("force", config.settings, {
      Lua = {
        runtime = { version = "LuaJIT", path = { "lua/?.lua", "lua/?/init.lua" } },
        workspace = { library = library, checkThirdParty = false },
      },
    })
  end,
})

-- 仅在对应语言服务启动时加载规范目录，按文件名和路径匹配配置文件。
local function load_schemas(language)
  return function(_, config)
    vim.pack.add { "https://github.com/b0o/SchemaStore.nvim" }
    local schemas = require("schemastore")[language].schemas()
    config.settings = vim.tbl_deep_extend("force", config.settings, {
      [language] = { schemas = schemas },
    })
  end
end

-- JSON 和 JSONC 使用同一套字段补全与校验规则。
vim.lsp.config("jsonls", {
  settings = { json = { validate = { enable = true } } },
  before_init = load_schemas "json",
})

-- YAML 使用同一份目录，关闭服务自带的目录下载，保留上游其他设置。
vim.lsp.config("yamlls", {
  settings = { yaml = { schemaStore = { enable = false, url = "" } } },
  before_init = load_schemas "yaml",
})

-- 使用安装检查选中的 TypeScript 7 命令，保留上游的语言服务设置。
vim.lsp.config("tsc", {
  cmd = function(dispatchers, config)
    local cmd = assert(node.typescript(config.root_dir), "TypeScript 7+ required")
    return vim.lsp.rpc.start({ cmd, "--lsp", "--stdio" }, dispatchers)
  end,
})

-- 只让 vtsls 处理 Vue 组件中的脚本，普通 JS / TS 继续使用 tsc。
vim.lsp.config("vtsls", {
  filetypes = { "vue" },
  before_init = function(_, config)
    -- 先查项目依赖，再使用 Mason 随 Vue 服务安装的插件。
    local location = vim.fs.joinpath(config.root_dir, "node_modules/@vue/language-server")
    if not vim.uv.fs_stat(location) then
      location = vim.fs.joinpath(
        vim.fn.stdpath "data",
        "mason/packages/vue-language-server/node_modules/@vue/language-server"
      )
    end
    local plugin = {
      name = "@vue/typescript-plugin",
      location = location,
      languages = { "vue" },
      configNamespace = "typescript",
    }
    config.settings = vim.tbl_deep_extend(
      "force",
      config.settings or {},
      { vtsls = { tsserver = { globalPlugins = { plugin } } } }
    )
  end,
})

-- 全局启用的语言服务在每个缓冲区单独判断，避免一个项目改变其他项目的选择。
local function restrict(name, spec)
  local config = vim.lsp.config[name]
  if not config then return end
  vim.lsp.config(name, {
    -- 阻止 Ruff 等服务在连接后重新注册已交给 Conform 的格式化能力。
    capabilities = {
      textDocument = {
        formatting = { dynamicRegistration = false },
        rangeFormatting = { dynamicRegistration = false },
      },
    },
    root_dir = function(buf, on_dir)
      local tools = vim.b[buf].language_tools or {}
      local extra = (tools.extra or {})[name]
      if tools.server ~= name and tools.lint ~= name and not extra then return end
      -- 两个包可能先后装好。后一个启用时 Neovim 会重新检查已打开的缓冲区。
      if name == "vue_ls" and vim.fn.executable "vtsls" == 0 then return end
      if name == "vtsls" and vim.fn.executable "vue-language-server" == 0 then return end
      if spec.requires and vim.fn.executable(spec.requires) == 0 then return end
      if extra then return on_dir(extra) end
      if tools.lint == name and tools.lint_root then return on_dir(tools.lint_root) end
      if name == "tsc" and not node.typescript(tools.root) then return end
      if tools.server == name and tools.root then return on_dir(tools.root) end
      if spec.project_bin then return on_dir(node.root(buf, config.root_markers)) end
      -- 保留上游的项目识别、版本检查和工作区复用逻辑。
      if type(config.root_dir) == "function" then return config.root_dir(buf, on_dir) end
      on_dir(
        vim.fs.root(buf, config.root_markers) or vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
      )
    end,
  })
end
for name, spec in pairs(servers) do
  restrict(name, spec)
end

-- 同一个工具能做多件事时，格式化统一交给 Conform，悬停文档留给主语言服务。
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if not client then return end
    local tools = vim.b[event.buf].language_tools or {}
    if client.name == tools.lint then client.server_capabilities.hoverProvider = false end
    -- HTML 等服务可能同时处理有、无 Prettier 配置的子目录，由 :Format 逐文件选择。
    local spec = servers[client.name]
    if
      client.name == tools.lint
      or (tools.extra or {})[client.name]
      or (spec and spec.external_format)
    then
      client.server_capabilities.documentFormattingProvider = false
      client.server_capabilities.documentRangeFormattingProvider = false
    end
  end,
})

-- 保留列表安装后的自动启用，跳过已由预设接管的同类服务和纯格式化工具。
require("mason-lspconfig").setup {
  automatic_enable = {
    exclude = {
      "stylua",
      -- Markdown 只用 rumdl 的 fmt 命令，安装后不启动检查服务。
      "rumdl",
      "emmylua_ls",
      -- Dockerfile 和 Compose 已分别选用专用服务。
      "docker_language_server",
      "ts_ls",
      "tsgo",
      "pylsp",
      "jedi_language_server",
      "ruff_lsp",
    },
  },
}
