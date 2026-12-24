-- 文件、全文、符号、诊断和快捷键搜索。Space f 只作快捷键前缀。

local map = require "lib.map"

-- 搜索和通用选择菜单共用按需加载的 Picker。
local function pick(source, opts) require("plugins.snacks").picker.pick(source, opts) end

-- 按需读取当前缓冲区的 Markdown 标题，预览和跳转也使用未保存的内容。
local function headings()
  local buf = vim.api.nvim_get_current_buf()
  local tree = vim.treesitter.get_parser(buf, "markdown"):parse()[1]
  local query = assert(vim.treesitter.query.get("markdown", "headings"))
  local items = {}
  for id, node in query:iter_captures(tree:root(), buf) do
    local level = tonumber(query.captures[id]:sub(2))
    -- 合并跨行标题，去掉井号式标题末尾可选的闭合标记。
    local text = vim.trim(vim.treesitter.get_node_text(node, buf)):gsub("%s+", " ")
    if node:type() == "inline" then text = text:gsub(" #+$", "") end
    local row = node:start()
    table.insert(items, { buf = buf, pos = { row + 1, 0 }, text = text, level = level })
  end
  if #items == 0 then return vim.notify "当前文档没有标题" end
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

-- 按文件名模糊搜索。在 Git 仓库根目录也列出隐藏文件，仍遵守忽略规则。
map(
  "n",
  "<leader>ff",
  function() pick("files", { hidden = vim.uv.fs_stat ".git" ~= nil }) end,
  "Find files"
)

-- 包含隐藏文件和被忽略的文件，仍排除 .git 目录。
map(
  "n",
  "<leader>fF",
  function() pick("files", { hidden = true, ignored = true }) end,
  "Find all files"
)

-- 用 ripgrep 实时搜索文件内容，默认跳过隐藏和被忽略的文件。
map("n", "<leader>fw", function() pick "grep" end, "Find text")
-- 搜索光标下的完整单词，按字面匹配。
map("n", "<leader>fc", function() pick "grep_word" end, "Find word under cursor")
-- 在已打开的缓冲区中筛选。
map("n", "<leader>fb", function() pick "buffers" end, "Find buffers")
-- 查找最近打开过的文件，包括上次退出前编辑过的文件。
map("n", "<leader>fo", function() pick "recent" end, "Find recent files")
-- Markdown 搜索标题，其他文件搜索 LSP 符号；保留原生 gO 列表。
map("n", "<leader>fs", function()
  if vim.bo.filetype == "markdown" then return headings() end
  pick "lsp_symbols"
end, "Find document symbols or Markdown headings")
-- 大写 S 在整个工作区查找符号，输入时由语言服务器实时查询。
map("n", "<leader>fS", function() pick "lsp_workspace_symbols" end, "Find workspace symbols")
-- 在当前文件的诊断中筛选并跳转。
map("n", "<leader>fd", function() pick "diagnostics_buffer" end, "Find buffer diagnostics")
-- 大写 D 搜索当前工作目录内已有的诊断，不触发额外的项目扫描。
map("n", "<leader>fD", function() pick "diagnostics" end, "Find diagnostics in working directory")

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
