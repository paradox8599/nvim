-- nvim-treesitter 提供文件类型映射、解析器和查询规则，高亮交给 Neovim。
vim.pack.add {
  -- main 分支支持 Neovim 0.13；启动时注册文件类型，缺少解析器时才加载安装器。
  { src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" },
}

local api = vim.api
local ts = vim.treesitter

-- 用缓冲区已有的行数和字节偏移判断大小，不重新读文件。
local function large(buf)
  local lines = api.nvim_buf_line_count(buf)
  return lines >= 10000 or api.nvim_buf_get_offset(buf, lines) >= 256 * 1024
end

-- 只处理普通文件。Lua、Markdown 等可能已由内置 ftplugin 启动高亮。
local function language(buf)
  if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" then return end
  local path = api.nvim_buf_get_name(buf)
  if path == "" or path:find "://" then return end
  if large(buf) then
    if vim.b[buf].ts_highlight then ts.stop(buf) end
    return
  end
  -- CSV 和 TSV 使用 Neovim 内置的分列着色，跳过解析器加载和自动安装。
  local ft = vim.bo[buf].filetype
  if ft == "csv" or ft == "tsv" then return end
  if not vim.b[buf].ts_highlight then return ts.language.get_lang(ft) end
end

-- 先确认解析器和高亮规则都可用。文件类型改变时撤销这里启动的高亮。
local function highlight(buf, lang)
  if not ts.language.add(lang) or not ts.query.get(lang, "highlights") then return false end
  ts.start(buf, lang)
  vim.b[buf].undo_ftplugin = (vim.b[buf].undo_ftplugin or "")
    .. "\ncall v:lua.vim.treesitter.stop()"
  return true
end

-- 合并同一语言的安装请求，分批安装以免多个任务同时编译共享依赖。
local pending, attempted, busy = {}, {}, false
local function install()
  if not next(pending) then
    busy = false
    return
  end
  local langs = vim.tbl_keys(pending)
  require("nvim-treesitter").install(langs):await(vim.schedule_wrap(function(err, success)
    for _, lang in ipairs(langs) do
      -- 下载期间可能已经关闭、切换文件类型或又打开了同类文件。
      for buf in pairs(pending[lang]) do
        if language(buf) == lang then
          local ok, active = pcall(highlight, buf, lang)
          if not ok or not active then success = false end
        end
      end
      pending[lang] = nil
      attempted[lang] = true
    end
    if err or not success then
      vim.notify("Some Tree-sitter parsers are unavailable. See :TSLog", vim.log.levels.WARN)
    end
    install()
  end))
end

-- 优先使用系统命令；没有时复用 Mason，等 CLI 安装完成再开始编译。
local function prepare()
  if vim.fn.executable "tree-sitter" == 1 then return install() end
  -- 初始化 Mason 会把已安装的工具加入 PATH。
  local manager = require "languages.manager"
  if vim.fn.executable "tree-sitter" == 1 then return install() end
  manager.install("tree-sitter-cli", function(success)
    if success then return install() end
    pending, busy = {}, false
  end)
end

api.nvim_create_autocmd("FileType", {
  callback = function(event)
    local buf = event.buf
    local lang = language(buf)
    if not lang then return end
    local ok, active = pcall(highlight, buf, lang)
    if not ok then
      vim.notify(lang .. " · Highlighting failed. Try :TSUpdate", vim.log.levels.WARN)
      return
    end
    -- 离线时每种语言只尝试一次，手动装好后仍可直接启用。
    if active or attempted[lang] then return end

    -- 只安装上游目录中有解析器的语言，忽略纯文本和仅提供查询规则的条目。
    local parser = require("nvim-treesitter.parsers")[lang]
    if not parser or not parser.install_info or parser.tier == 4 then return end
    pending[lang] = pending[lang] or {}
    pending[lang][buf] = true
    if busy then return end
    busy = true
    vim.schedule(prepare)
  end,
})
