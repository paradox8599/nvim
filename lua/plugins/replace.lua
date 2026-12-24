-- 单文件替换使用原生 :substitute，项目替换首次使用时加载 grug-far。
local api = vim.api
local map = require "lib.map"

-- 输入替换命令时，屏幕外的匹配也在临时分屏中预览。
vim.opt.inccommand = "split"

-- 读取选区原文，不覆盖寄存器。整行和多行选区也作为搜索内容，范围仍是整个文件或项目。
local function selection()
  local lines = vim.fn.getregion(vim.fn.getpos "v", vim.fn.getpos ".", {
    type = vim.fn.mode(),
    exclusive = vim.o.selection == "exclusive",
  })
  vim.cmd.normal { args = { vim.keycode "<Esc>" }, bang = true }
  return table.concat(lines, "\n")
end

-- 预填内容按原文匹配，光标词额外限制词边界。路径改用 # 分隔，方便输入新路径。
local function substitute(text, word)
  local sep = text and text:find("/", 1, true) and "#" or "/"
  local pattern = ""
  if text then
    local literal = vim.fn.escape(text, "\\" .. sep):gsub("\n", [[\n]])
    pattern = [[\V]] .. (word and [[\<]] .. literal .. [[\>]] or literal)
  end
  -- g 处理行内所有匹配，c 逐个确认。预填时区分大小写，手写模式沿用全局搜索选项。
  local prefix = "%s" .. sep
  local cmd = prefix .. pattern .. sep .. sep .. (text and "gcI" or "gc")
  local pos = #prefix + 1 + (text and #pattern + 1 or 0)
  -- 直接设置命令行和光标位置，选区中的控制字符不会被当作按键执行。
  api.nvim_create_autocmd("CmdlineEnter", {
    pattern = ":",
    once = true,
    callback = function() vim.fn.setcmdline(cmd, pos) end,
  })
  api.nvim_feedkeys(":", "ni", false)
end

-- Git 项目从仓库根目录搜索，仓库外从文件目录开始。范围显示在 Paths 中，可以继续缩小。
local grug
local function project(text, word)
  if vim.fn.executable "rg" == 0 then
    return vim.notify("Project replace requires ripgrep", vim.log.levels.WARN)
  end
  local dir = vim.fn.expand "%:p:h"
  local root = vim.fs.root(dir, ".git") or dir
  if not grug then
    vim.pack.add {
      { src = "https://github.com/MagicDuck/grug-far.nvim", version = vim.version.range "1.x" },
    }
    grug = require "grug-far"
  end
  local flags
  if word then
    flags = "-F -w"
  elseif text then
    flags = text:find("\n", 1, true) and "-F -U" or "-F"
  end
  local instance = grug.open {
    -- 关闭后不在顶部文件栏保留搜索窗口。
    transient = true,
    -- 已明确选中的单个字符也允许搜索；手动输入保留两字符门槛。
    minSearchChars = text and 1 or 2,
    prefills = { search = text, flags = flags, paths = vim.fn.escape(root, " ") },
  }
  -- 预填搜索词后直接编辑替换内容，多行搜索词也能正确定位。
  if text then instance:when_ready(function() instance:goto_input "replacement" end) end
end

-- 普通模式输入搜索模式，可视模式使用选区。光标词只匹配完整单词。
local function bind(key, action, scope)
  map("n", "<leader>s" .. key, function() action() end, "Replace in " .. scope)
  map("x", "<leader>s" .. key, function()
    local text = selection()
    if text ~= "" then action(text) end
  end, "Replace selected text in " .. scope)
end
bind("s", substitute, "file")
bind("g", project, "project")

local function replace_word(action)
  -- <cword> 在空白或标点上可能取到后面的词，先检查光标处的字符。
  if vim.fn.matchstr(api.nvim_get_current_line(), [[^\k]], vim.fn.col "." - 1) == "" then
    return vim.notify "No word under cursor"
  end
  action(vim.fn.expand "<cword>", true)
end
map("n", "<leader>se", function() replace_word(substitute) end, "Replace word in file")
map("n", "<leader>sw", function() replace_word(project) end, "Replace word in project")
