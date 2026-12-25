-- 文本编辑插件和快捷键。具体版本由 vim.pack 的锁文件记录。

local map = require "lib.map"

vim.pack.add {
  -- ys 添加、cs 替换、ds 删除成对符号；选中后按 S 包裹选区，按 R 仍可整行替换。
  {
    src = "https://github.com/kylechui/nvim-surround",
    version = vim.version.range "4.x",
  },
}

-- 首次在普通缓冲区进入插入模式时加载自动配对，跳过搜索框等特殊窗口。
vim.api.nvim_create_autocmd("InsertEnter", {
  callback = function(event)
    if vim.bo[event.buf].buftype ~= "" then return end
    require "plugins.autopairs"
    return true
  end,
})

-- 首次打开带标签的 Web 文件时加载。输入 > 补全结束标签，退出插入模式时同步标签名。
local tag_types = { "html", "javascriptreact", "typescriptreact", "vue", "svelte", "astro" }
vim.api.nvim_create_autocmd("FileType", {
  pattern = tag_types,
  callback = function(event)
    if vim.bo[event.buf].buftype ~= "" then return end
    vim.pack.add { "https://github.com/windwp/nvim-ts-autotag" }
    -- 插件加载后还会监听其他文件，显式限定范围，避免影响 Markdown 的 > 引用。
    local enabled = {}
    for _, ft in ipairs(tag_types) do
      enabled[ft] = { enable_close = true, enable_rename = true }
    end
    require("nvim-ts-autotag").setup {
      opts = { enable_close = false, enable_rename = false },
      per_filetype = enabled,
    }
    -- 插件的 FileType 监听从下个文件生效，当前文件也要立即绑定。
    require("nvim-ts-autotag.internal").attach(event.buf)
    return true
  end,
})

-- 普通模式下首次按 Ctrl-a 或 Ctrl-x 时加载 Dial，可视模式保留原生批量编号。
local function dial(direction) require("plugins.dial").manipulate(direction, "normal") end

-- Ctrl-a 增加数值或向前切换，支持 5 Ctrl-a 等次数前缀。
map("n", "<C-a>", function() dial "increment" end, "Increment or cycle forward")
-- Ctrl-x 减少数值或反向切换。
map("n", "<C-x>", function() dial "decrement" end, "Decrement or cycle backward")

-- 首次使用时加载 TreeSJ，按光标所在的语法结构切换单行和多行。
local treesj
map("n", "<leader>j", function()
  if not treesj then
    vim.pack.add { "https://github.com/Wansmer/treesj" }
    treesj = require "treesj"
    treesj.setup {
      -- 只绑定 Space j，保留 Space m 和 Space s 给 Markdown 和搜索替换。
      use_default_keymaps = false,
      -- 沿用旧配置，手动合行时允许超过默认的 120 列。
      max_join_length = 99999,
      -- 不占用原生的 . 重复编辑。
      dot_repeat = false,
    }
  end
  treesj.toggle()
end, "Split or join code structure")
