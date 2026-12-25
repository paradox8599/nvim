-- 文件、全文、符号、诊断和快捷键搜索。Space f 只作快捷键前缀。

local map = require "lib.map"

-- 搜索和通用选择菜单共用按需加载的 Picker。
local function pick(source, opts) require("plugins.snacks").picker.pick(source, opts) end

-- 按需读取当前缓冲区的 Markdown 标题，预览和跳转也使用未保存的内容。
local function document_headings()
  local items = require("languages.markdown_headings").items()
  if #items == 0 then return vim.notify "No headings in this document" end
  pick("markdown_headings", {
    items = items,
    -- 预览始终展开，保留编辑窗口原来的折叠状态。
    win = { preview = { wo = { foldenable = false, wrap = true } } },
    -- 缩进和井号只用于展示，不参与模糊匹配。
    format = function(item)
      local prefix = ("  "):rep(item.level - 1) .. ("#"):rep(item.level) .. " "
      return { { prefix, "@markup.heading." .. item.level }, { item.text } }
    end,
    -- 用 G 记录跳转位置，展开目标并居中，避免 Picker 的默认跳转改写全局折叠选项。
    confirm = function(picker, item)
      picker:close()
      if item then vim.cmd.normal { args = { item.pos[1] .. "Gzvzz" }, bang = true } end
    end,
  })
end

-- 重新打开上一次搜索，保留筛选内容、选中项和列表位置。
map(
  "n",
  "<leader>f<CR>",
  function() require("plugins.snacks").picker.resume() end,
  "Resume previous search"
)

-- 按文件名模糊搜索。在 Git 仓库根目录也列出隐藏文件，仍遵守忽略规则。
map(
  "n",
  "<leader>ff",
  function() pick("files", { hidden = vim.uv.fs_stat ".git" ~= nil }) end,
  "Find files"
)

-- 固定来源的搜索共用前缀和说明。Picker 会写入选项，每次打开时传入独立副本。
local function find(key, source, desc, opts)
  map(
    "n",
    "<leader>f" .. key,
    function() pick(source, opts and vim.deepcopy(opts)) end,
    "Find " .. desc
  )
end

-- 大写 F / W 同时包含隐藏和被忽略的文件，仍排除 .git 目录。
local include_ignored = { hidden = true, ignored = true }
find("F", "files", "all files", include_ignored)
find("w", "grep", "text")
find("W", "grep", "text including hidden and ignored files", include_ignored)
find("l", "lines", "lines in buffer")
find("c", "grep_word", "word under cursor")
find("b", "buffers", "buffers")
find("n", "notifications", "notification history")
find("r", "registers", "registers")
find("C", "commands", "commands")
find("h", "help", "help tags")
find(";", "pickers", "all pickers")
find("d", "diagnostics_buffer", "buffer diagnostics")
find("D", "diagnostics", "diagnostics in working directory")

-- 按当前窗口工作目录的边界过滤，兼容根目录，不匹配其他路径中间的同名目录。
find("o", "recent", "recent files in working directory", {
  title = "Recent files in working directory",
  filter = {
    filter = function(item, ctx) return vim.fs.relpath(ctx.cwd, item.file) ~= nil end,
  },
})
find("O", "recent", "recent files everywhere")

-- 搜索当前工作目录的 TODO、FIXME 等标记；从首页也能直接打开。
map("n", "<leader>ft", function()
  if vim.fn.executable "rg" == 0 then
    return vim.notify("TODO search requires ripgrep (rg)", vim.log.levels.WARN)
  end
  require "plugins.todo"
  pick "todo_comments"
end, "Find TODO comments")

-- Markdown 搜索标题，其他文件搜索 LSP 符号；保留原生 gO 列表。
map("n", "<leader>fs", function()
  if vim.bo.filetype == "markdown" then return document_headings() end
  pick "lsp_symbols"
end, "Find document symbols or Markdown headings")
-- Markdown 在项目内按标题和文件名搜索，其他类型仍交给语言服务器。
map("n", "<leader>fS", function()
  if vim.bo.filetype ~= "markdown" then return pick "lsp_workspace_symbols" end
  local headings = require "languages.markdown_headings"
  require("languages.markdown_project").pick("Project headings", nil, function(doc, items)
    for _, item in ipairs(headings.items(doc.text)) do
      item.file, item.buf = doc.path, doc.buf
      item.line = ("#"):rep(item.level) .. " " .. item.text
      table.insert(items, item)
    end
  end)
end, "Find workspace symbols or Markdown headings")

-- 按需读取所有模式的映射，沿用 which-key 的说明。回车只关闭列表，避免在错误模式执行按键。
map("n", "<leader>fk", function()
  local label = require "ui.which-key.labels"
  -- Matchit 等映射没有 desc 时，使用现有预设补全说明，不把预设本身当作映射。
  local hints = {}
  for _, hint in ipairs(require("which-key.config").mappings) do
    if hint.preset then hints[hint.mode .. hint.lhs] = hint.desc end
  end
  pick("keymaps", {
    title = "All keymaps",
    layout = "select",
    -- 在文件树等特殊窗口查询时，关闭后回到原窗口。
    main = { current = true },
    confirm = "close",
    transform = function(item)
      local m = item.item
      -- 过滤提示菜单的触发器；同一模式和按键优先显示当前文件的局部映射。
      if m.desc and m.desc:find "^which%-key%-trigger" then return false end
      if m.buffer == 0 and vim.fn.maparg(m.lhs, m.mode, false, true).buffer == 1 then
        return false
      end
      item.key = m.lhs:gsub(" ", "<Space>")
      item.desc = label(m.desc or hints[m.mode .. m.lhs] or m.rhs or "No description")
      item.text = m.mode .. " " .. item.key .. " " .. item.desc
    end,
    -- 列表中只显示模式、按键和说明，按 Alt-P 可查看映射来源。
    format = function(item)
      return {
        { item.mode .. "  ", "SnacksPickerKeymapMode" },
        { ("%-16s "):format(item.key), "SnacksPickerKeymapLhs" },
        { item.desc },
      }
    end,
  })
end, "Find all keymaps")
