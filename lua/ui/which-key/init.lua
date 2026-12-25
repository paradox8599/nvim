-- 组合键提示。自定义按键和说明只在各功能模块用 map 定义。

-- preset 让映射本身的说明优先，分组随当前窗口可用的按键显示。
local spec = {
  preset = true,
  { "<leader>", group = "Shortcuts", mode = "nx" },
  { "<leader><leader>", group = "Undo" },
  { "<leader>f", group = "Find" },
  { "<leader>s", group = "Search and Replace", mode = "nx" },
  { "<leader>b", group = "Buffer" },
  { "<leader>g", group = "Git", mode = "nx" },
  { "<leader>l", group = "LSP", mode = "nx" },
  { "<leader>m", group = "Markdown", mode = "nx" },
  { "<leader>t", group = "Tools" },
  { "<leader>u", group = "UI" },
  { "<C-g>", group = "Surround", mode = "i" },
  { "[", group = "Previous", mode = "nxo" },
  { "]", group = "Next", mode = "nxo" },
  { "g", group = "Navigation and editing", mode = "nxo" },
  { "gr", group = "LSP", mode = "nx" },
  { "z", group = "Folds and view", mode = "nx" },

  -- 修正 which-key 3.x 的括号导航预设，往上找左括号，往下找右括号。
  { "[<", hidden = true },
  { "]<", hidden = true },
  { "](", hidden = true },
  { "]{", hidden = true },
  { "[(", desc = "Previous unmatched (" },
  { "[{", desc = "Previous unmatched {" },
  { "])", desc = "Next unmatched )" },
  { "]}", desc = "Next unmatched }" },

  -- Matchit 的部分映射没有说明，避免直接显示内部命令名。
  { "[%", desc = "Previous unmatched group", mode = "xo" },
  { "]%", desc = "Next unmatched group", mode = "xo" },
  { "g%", desc = "Previous matching delimiter", mode = "nxo" },
  { "a%", desc = "Select matching group", mode = "x" },
}

-- 所有模式自动识别前缀。提前提示 d、c、y，避免先等待 ds、cs、ys 的映射超时。
local triggers = { { "<auto>", mode = "nixsotc" } }
-- 展开 yi、da 等菜单时补上当前文件的局部文本对象，说明直接取自操作符映射。
local function objects(op, prefix)
  local items = {}
  for _, key in ipairs(vim.api.nvim_buf_get_keymap(0, "o")) do
    if key.desc and #key.lhs == 2 and key.lhs:sub(1, 1) == prefix then
      -- 动态菜单只返回最后一键，执行时补回操作符、寄存器和文本对象前缀。
      local function run()
        local reg = vim.v.register == '"' and "" or '"' .. vim.v.register
        vim.api.nvim_feedkeys(reg .. op .. key.lhs, "mit", false)
      end
      table.insert(items, { key.lhs:sub(2), run, desc = key.desc })
    end
  end
  return items
end

-- 普通模式下的操作符也沿用 which-key 的移动和文本对象预设。
local presets = require "which-key.plugins.presets"
for op, line in pairs { d = "Delete line", c = "Change line", y = "Yank line" } do
  table.insert(triggers, { op, mode = "n" })
  table.insert(spec, { op .. op, desc = line })
  table.insert(spec, { op .. "g", group = "Motions" })
  for _, items in ipairs { presets.motions, presets.text_objects } do
    for _, item in ipairs(items) do
      local hint = { op .. item[1], desc = item.desc, group = item.group }
      if item[1] == "i" or item[1] == "a" then
        hint.expand = function() return objects(op, item[1]) end
      end
      table.insert(spec, hint)
    end
  end
end

require("which-key").setup {
  -- 停顿 300 毫秒后提示，不改变 Neovim 的按键等待时间。
  delay = 300,
  -- 把操作提示放进下边框，避免独立的帮助浮窗再套一层边框。
  show_help = false,
  win = {
    -- 允许遮住光标，避免靠近底部时菜单被压缩。
    no_overlap = false,
    border = vim.o.winborder,
    footer = " Esc close   Backspace back   Ctrl-D/U scroll ",
    footer_pos = "center",
  },
  triggers = triggers,
  spec = spec,
  -- 只转换显示文字，不更改映射。
  replace = { desc = { require "ui.which-key.labels" } },
}
