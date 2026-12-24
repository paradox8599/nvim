-- 语言工具入口。空启动不扫描工具目录，首次编辑文件或使用安装命令时再加载。
local presets = require "languages.presets"

-- 按需安装解析器，使用内置 Tree-sitter 高亮，大文件保留传统语法高亮。
require "languages.treesitter"

-- 只为启用了 Tree-sitter 高亮的 Markdown 文档设置折叠和渲染，跳过大文件。
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function(event)
    if not vim.b[event.buf].ts_highlight or vim.bo[event.buf].buftype ~= "" then return end
    -- 按章节和代码块折叠，打开文档时全部展开。切换文件类型时恢复窗口设置。
    local win = vim.wo[0][0]
    win.foldlevel = 99
    win.foldexpr = vim.treesitter.foldexpr
    win.foldmethod = "expr"
    -- 保留首行原文，避免标题图标盖住原生折叠摘要的前缀。
    win.foldtext = function()
      local first, last = vim.v.foldstart, vim.v.foldend
      return ("%s   ··· %d lines"):format(vim.fn.getline(first), last - first + 1)
    end
    -- 摘要后留白，不用点号填满整行。
    vim.opt_local.fillchars:append "fold: "
    vim.b.undo_ftplugin = vim.b.undo_ftplugin
      .. "\nsetlocal foldmethod< foldexpr< foldlevel< foldtext< fillchars<"

    -- 首次打开时加载渲染插件，后续文档复用同一模块。
    require "languages.markdown"
  end,
})

-- 在语言服务启动前注册原生补全，普通文本也可使用单词补全。
require "languages.completion"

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
    if not preset then
      vim.b[buf].language_tools = nil
      -- 预设外只需恢复自选服务，延后到首屏绘制之后。
      if
        not package.loaded["languages.manager"]
        and vim.uv.fs_stat(vim.fn.stdpath "data" .. "/mason/packages")
      then
        vim.schedule(function() require "languages.manager" end)
      end
      return
    end
    -- 先记录选择，再启用服务。vim.lsp.enable 会立即检查已经打开的文件。
    local tools = preset(vim.fs.dirname(path), buf)
    vim.b[buf].language_tools = tools
    require("languages.manager").ensure(buf, tools)
  end,
})

-- 允许在空缓冲区直接打开工具列表。命令本身由 Mason 和 mason-lspconfig 注册。
vim.api.nvim_create_autocmd("CmdUndefined", {
  pattern = { "Mason*", "LspInstall", "LspUninstall" },
  callback = function() require "languages.manager" end,
})

-- 通过 :Format 或 Space lf 手动格式化，保存时不自动运行。
vim.api.nvim_create_user_command("Format", function()
  local format = (vim.b.language_tools or {}).format
  if format == false then return vim.notify "项目已关闭格式化" end
  if format then
    -- 指定的工具暂时缺失也不切换风格，交给 Conform 提示。
    require("languages.format").format { formatters = { format }, async = true }
    return
  end
  -- 没有独立格式化器时只调用一个支持格式化的语言服务器。
  local clients = vim.lsp.get_clients { bufnr = 0, method = "textDocument/formatting" }
  table.sort(clients, function(a, b) return a.name < b.name end)
  if not clients[1] then return vim.notify "当前文件没有可用的格式化器" end
  vim.lsp.buf.format { id = clients[1].id, async = true }
end, { desc = "Format buffer with the selected project tool" })
