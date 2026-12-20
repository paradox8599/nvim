-- 空启动时显示 Snacks Dashboard。直接打开文件或目录时不加载 Snacks。
if vim.fn.argc(-1) > 0 then return end

-- 保留 NEOVIM 字符画，窗口放不下时改用单行标题。
local function header(dashboard)
  local size = dashboard:size()
  dashboard.opts.width = math.min(60, math.max(20, size.width - 2))
  if size.width < 50 or size.height < 14 then return { header = "NEOVIM", padding = 1 } end
  return { section = "header" }
end

-- 等待启动命令和标准输入处理完毕，跳过无界面和已有内容的窗口。
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    if #vim.api.nvim_list_uis() == 0 or vim.bo.modified or vim.api.nvim_buf_get_name(0) ~= "" then
      return
    end

    local snacks = require "plugins.snacks"
    -- 启动页下方留白，不显示文件末尾的波浪号。
    snacks.config.style("dashboard", { wo = { fillchars = "eob: " } })
    snacks.config.dashboard = {
      sections = {
        header,
        -- 按 1 到 5 打开对应的最近文件。
        { section = "recent_files", title = "Recent Files", indent = 2, limit = 5 },
      },
    }
    snacks.dashboard.setup()
  end,
})
