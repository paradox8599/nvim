-- 按需加载 Snacks 的通用输入框和选择菜单，命令行和搜索仍由 UI2 显示。

-- 用普通映射等末字写入后再提交。补全菜单打开时，回车只接受候选。
local function enter(win)
  if vim.fn.pumvisible() == 1 then
    vim.api.nvim_feedkeys(vim.keycode "<C-y>", "ni", false)
  else
    win:execute "confirm"
  end
end

-- 重命名等文本输入使用单行浮窗，连同上下边框一起居中。
local function input(opts, on_confirm)
  local win = {
    border = vim.o.winborder,
    row = function() return math.floor((vim.o.lines - 3) / 2) end,
    keys = { i_cr = { "<CR>", enter, mode = { "i", "n" }, expr = false } },
  }
  local options = vim.tbl_deep_extend("force", { win = win }, opts or {})
  require("plugins.snacks").input(options, on_confirm)
end

-- 代码操作、复制路径等使用 Picker 的居中选择菜单，可输入文字筛选。
local function choose(items, opts, on_choice)
  -- 在居中前确定总高度：列表最多占半屏，另留输入行和分隔线。
  local function fit(layout)
    layout.layout.height = math.max(2, math.min(#items, math.floor(vim.o.lines / 2))) + 2
  end
  local defaults = { snacks = { layout = { config = fit } } }
  local options = vim.tbl_deep_extend("force", defaults, opts or {})
  require("plugins.snacks").picker.select(items, options, on_choice)
end

vim.ui.input = input
vim.ui.select = choose
