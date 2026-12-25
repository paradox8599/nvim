-- 使用 Neovim 0.13 的实验性界面 UI2 显示命令行和消息。

-- 平时让状态栏贴底，消息临时覆盖底部，长输出按 g< 展开。
vim.opt.cmdheight = 0
local ui = require "vim._core.ui2"
ui.enable {}

-- UI2 共用输入和消息窗口，仅在命令或搜索输入期间保持居中。
local active = false

-- 输入框最多宽 60 列，窄窗口两侧各留一列空白和一列边框。
local function center()
  if not active or not vim.api.nvim_win_is_valid(ui.wins.cmd) then return end
  local width = math.max(1, math.min(60, vim.o.columns - 4))
  vim.api.nvim_win_set_config(ui.wins.cmd, {
    relative = "editor",
    row = math.floor((vim.o.lines - 3) / 2),
    col = math.floor((vim.o.columns - width - 2) / 2),
    width = width,
    border = vim.o.winborder,
  })
end

-- 只移动命令和正反向搜索，保留确认提示的位置。
vim.api.nvim_create_autocmd({ "CmdlineEnter", "CmdlineLeave" }, {
  pattern = { ":", "/", [[\?]] },
  callback = function(event)
    if vim.v.event.cmdlevel > 1 then return end
    local win = ui.wins.cmd
    if event.event == "CmdlineEnter" then
      if not vim.api.nvim_win_is_valid(win) then return end
      active = true
      center()
      -- UI2 移走上一条消息时会清掉边框，等它完成后补回。
      if not vim.api.nvim_win_get_config(win).hide then
        vim.schedule(function()
          -- 批量输入已触发补全时，保留菜单定位时的边框尺寸。
          if not active or vim.fn.pumvisible() == 1 then return end
          center()
          vim.cmd.redraw()
        end)
      end
    elseif active then
      active = false
      if not vim.api.nvim_win_is_valid(win) then return end
      -- UI2 共用输入和消息窗口，执行命令前恢复底部全宽布局。
      vim.api.nvim_win_set_config(win, {
        relative = "laststatus",
        row = 1,
        col = 0,
        width = 10000,
        border = "none",
      })
    end
  end,
})

-- 输入期间调整终端大小时重新居中。
vim.api.nvim_create_autocmd("VimResized", { callback = center })
