-- 通过 Snacks 浮动终端打开 Lazygit，按键时才加载对应模块并启动进程。

local map = require "lib.map"

-- Snacks 会把配色写入缓存目录，新配置首次运行时这个目录可能还不存在。
local function lazygit()
  vim.fn.mkdir(vim.fn.stdpath "cache", "p")
  return require("plugins.snacks").lazygit
end

-- 打开当前工作目录所属仓库的主界面。
map("n", "<leader>gg", function() lazygit().open() end, "Open Lazygit")

-- 按当前文件过滤提交历史，文件可以位于另一个仓库。
map("n", "<leader>gf", function()
  if vim.bo.buftype ~= "" or vim.api.nvim_buf_get_name(0) == "" then
    vim.notify("Open a file to view its Git history", vim.log.levels.WARN)
    return
  end
  lazygit().log_file()
end, "Show file history in Lazygit")

-- 直接聚焦当前工作目录所属仓库的提交列表。
map("n", "<leader>gl", function() lazygit().log() end, "Show commit history in Lazygit")
