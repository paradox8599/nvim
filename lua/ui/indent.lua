-- 用 Snacks 显示缩进层级，突出光标所在的代码块。

-- 打开或新建文件时启用；直接在未命名缓冲区输入时也启用。
vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "InsertEnter" }, {
  callback = function(event)
    if vim.bo[event.buf].buftype ~= "" then return end

    local snacks = require "plugins.snacks"
    snacks.config.indent = {
      -- 用细竖线标记每级缩进。
      indent = { char = "▏" },
      -- 高亮当前作用域的竖线，不给代码加下划线。
      scope = { enabled = true, char = "▏", underline = false },
      -- 高亮从上向下展开，每步 20 毫秒，总时长最多 120 毫秒。
      animate = { enabled = true, style = "down", duration = { step = 20, total = 120 } },
    }
    snacks.indent.enable()
    -- 启用后由 Snacks 管理所有窗口，移除这条自动命令。
    return true
  end,
})
