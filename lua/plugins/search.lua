-- 文件、全文和诊断搜索。Space f 只作快捷键前缀，搜索范围默认是当前工作目录。

local map = require "lib.map"

-- 首次搜索才加载 Picker，保留原生选择菜单。
local function pick(source, opts) require("plugins.snacks").picker.pick(source, opts) end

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
-- 在当前文件的诊断中筛选并跳转。
map("n", "<leader>fd", function() pick "diagnostics_buffer" end, "Find buffer diagnostics")
-- 大写 D 搜索当前工作目录内已有的诊断，不触发额外的项目扫描。
map("n", "<leader>fD", function() pick "diagnostics" end, "Find diagnostics in working directory")
