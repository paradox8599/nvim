-- 语言工具入口。空启动不扫描工具目录，首次编辑文件或使用安装命令时再加载。
local presets = require "languages.presets"

vim.filetype.add {
  extension = {
    -- 与项目搜索一致，打开和补全链接时也识别大写 .MD。
    MD = "markdown",
    -- 沿用 .dockerignore 的高亮，避免把 Dockerfile.dockerignore 误识别为 Dockerfile。
    dockerignore = "gitignore",
  },
  pattern = {
    -- 普通 .log 使用内置日志高亮，优先保留系统日志等专用文件类型。
    [".*%.[lL][oO][gG]"] = { "log", { priority = -math.huge } },
    -- Compose 及其覆盖文件使用专用服务，其他 YAML 仍由 yamlls 处理。
    ["compose%.ya?ml"] = "yaml.docker-compose",
    ["compose%..+%.ya?ml"] = "yaml.docker-compose",
    ["docker%-compose%.ya?ml"] = "yaml.docker-compose",
    ["docker%-compose%..+%.ya?ml"] = "yaml.docker-compose",
  },
}

-- 按需安装解析器，使用内置 Tree-sitter 高亮，大文件保留传统语法高亮。
require "languages.treesitter"

-- 大文件也保留折行设置。只有已启用 Tree-sitter 高亮的普通文档才折叠和渲染。
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function(event)
    local fold = vim.b[event.buf].ts_highlight and vim.bo[event.buf].buftype == ""
    require("languages.markdown_windows").setup(fold)
    if fold then require "languages.markdown" end
  end,
})

-- 在语言服务启动前注册原生补全，普通文本也可使用单词补全。
require "languages.completion"

-- 按服务合并语言服务器上报的进度。
require "languages.progress"

-- 在光标所在行下方展开诊断详情。
require "languages.diagnostics"

-- 默认显示当前行的类型和参数提示，所有文件共用显示设置。
require "languages.hints"

-- 仅在语言服务支持时启用引用高亮和对应的代码跳转。
require "languages.navigation"

-- 保留原生 LSP 编辑键，注册文件级操作和 Space l 快捷键。
require "languages.actions"

-- 只给磁盘上的普通文件选择预设。未列出的语言仍可通过 :LspInstall 自选。
vim.api.nvim_create_autocmd("FileType", {
  callback = function(event)
    local buf = event.buf
    local path = vim.api.nvim_buf_get_name(buf)
    if vim.bo[buf].buftype ~= "" or path == "" or path:find "://" then return end
    local preset = presets[event.match]
    -- 先记录选择，再启用服务。vim.lsp.enable 会立即检查已经打开的文件。
    local tools = preset and preset(vim.fs.dirname(path), buf)
    vim.b[buf].language_tools = tools
    if tools and next(tools) then
      require("languages.manager").ensure(buf, tools)
    elseif
      not package.loaded["languages.manager"]
      and vim.uv.fs_stat(vim.fn.stdpath "data" .. "/mason/packages")
    then
      -- 没选中工具时仍恢复手动安装的其他服务，延后到首屏绘制之后。
      vim.schedule(function() require "languages.manager" end)
    end
  end,
})

-- 文件改名、另存和重新连接时，保持语言服务与当前文档同步。
require "languages.documents"

-- vim.lsp.enable 注册的 FileType 回调要排在上面的预设选择之后。
require "languages.dependencies"

-- 允许在空缓冲区直接打开工具列表。命令本身由 Mason 和 mason-lspconfig 注册。
vim.api.nvim_create_autocmd("CmdUndefined", {
  pattern = { "Mason*", "LspInstall", "LspUninstall" },
  callback = function() require "languages.manager" end,
})
