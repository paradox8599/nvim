-- 按文件限制语言服务器，沿用 nvim-lspconfig 的启动参数和工作区识别。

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

-- 全局启用的语言服务在每个缓冲区单独判断，避免一个项目改变其他项目的选择。
local function restrict(name, role)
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
      if tools[role] ~= name then return end
      -- 保留上游的项目识别、版本检查和工作区复用逻辑。
      if type(config.root_dir) == "function" then return config.root_dir(buf, on_dir) end
      on_dir(
        vim.fs.root(buf, config.root_markers) or vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
      )
    end,
  })
end
for _, name in ipairs {
  "ty",
  "basedpyright",
  "pyright",
  "pyrefly",
  "tsc",
  "denols",
  "jsonls",
  "yamlls",
} do
  restrict(name, "server")
end
for _, name in ipairs { "ruff", "biome", "eslint", "oxlint" } do
  restrict(name, "lint")
end

-- 同一个工具能做多件事时，格式化统一交给 Conform，悬停文档留给主语言服务。
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if not client then return end
    local tools = vim.b[event.buf].language_tools or {}
    if client.name == tools.lint then client.server_capabilities.hoverProvider = false end
    if tools.format ~= nil and (client.name == tools.server or client.name == tools.lint) then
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
      "vtsls",
      "ts_ls",
      "tsgo",
      "pylsp",
      "jedi_language_server",
      "ruff_lsp",
    },
  },
}
