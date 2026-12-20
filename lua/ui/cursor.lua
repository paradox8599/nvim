-- 终端中的光标拖尾。Neovide 自带光标动画，避免重复绘制。
if vim.g.neovide then return end

-- 使用 smear-cursor 0.6 系列，具体版本由 vim.pack 锁定。
vim.pack.add {
  { src = "https://github.com/sphamba/smear-cursor.nvim", version = vim.version.range "0.6" },
}

require("smear_cursor").setup {
  -- 在同一窗口内，纵向移动至少 3 行或横向移动至少 10 列时才显示拖尾。
  min_vertical_distance_smear = 3,
  min_horizontal_distance_smear = 10,
  -- 切换文件或窗口时不受距离限制。
  smear_between_buffers = true,
  -- 输入文字和使用命令行时保持光标即时移动。
  smear_insert_mode = false,
  smear_to_cmd = false,
}
