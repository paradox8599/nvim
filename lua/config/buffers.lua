-- 缓冲区导航和关闭操作，保留 Neovim 的窗口布局。

local map = require "lib.map"

-- 第一次显示普通文件时恢复上次离开的位置。跳过差异窗口和临时提交信息，
-- 也不覆盖搜索、链接等已经指定的位置，不给 Ctrl-o 增加一次跳转。
vim.api.nvim_create_autocmd("BufWinEnter", {
  callback = function(event)
    if event.buf ~= vim.api.nvim_get_current_buf() then return end
    if vim.b[event.buf].position_checked or vim.bo.buftype ~= "" or event.file == "" then return end
    vim.b[event.buf].position_checked = true
    if
      vim.wo.diff
      or vim.bo.filetype:find "commit"
      or vim.bo.filetype == "gitrebase"
      or vim.bo.filetype == "xxd"
      or event.file:find "://"
    then
      return
    end
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    if row ~= 1 or col ~= 0 then return end
    local last, offset = unpack(vim.api.nvim_buf_get_mark(event.buf, '"'))
    if
      (last > 1 or last == 1 and offset > 0) and last <= vim.api.nvim_buf_line_count(event.buf)
    then
      vim.cmd.normal { args = { 'g`"zv' }, bang = true }
    end
  end,
})

-- Tab 切换到下一个缓冲区，支持用数字指定步数，例如 2Tab。
map("n", "<Tab>", function() vim.cmd.bnext { count = vim.v.count1 } end, "Next buffer")
-- Shift-Tab 反向切换，首尾循环。
map("n", "<S-Tab>", function() vim.cmd.bprevious { count = vim.v.count1 } end, "Previous buffer")
-- 显式区分 Ctrl-I 和 Tab，让支持独立按键编码的终端保留跳转历史前进功能。
map("n", "<C-i>", "<C-i>", "Jump forward")

-- 用原生 Ctrl-^ 在最近两个缓冲区间切换。若想恢复 Space k，取消下一行的注释即可。
-- map("n", "<leader>k", "<C-^>", "Alternate buffer")

-- 先确认未保存的修改，取消或写入失败时不切换任何窗口。
local function close_buffer()
  local buf = vim.api.nvim_get_current_buf()
  -- 锁定窗口不能换文件。在确认保存或改动分屏前先检查所有窗口。
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if vim.wo[win].winfixbuf then
      return vim.notify("Buffer is locked in a window (winfixbuf)", vim.log.levels.WARN)
    end
  end
  local discard = false
  if vim.bo[buf].modified then
    local name = vim.fn.expand "%:t"
    local label = name ~= "" and name or "[No Name]"
    local choice = vim.fn.confirm("Save changes to " .. label .. "?", "&Save\n&Discard\n&Cancel", 3)
    if choice == 1 then
      if vim.api.nvim_buf_get_name(buf) == "" then
        local path = vim.fn.input("Save as: ", "", "file")
        if path == "" then return end
        -- 展开家目录，但把 #、% 等字符按文件名原样保存。
        vim.cmd.saveas { args = { vim.fs.abspath(path) }, magic = { file = false } }
      else
        vim.cmd.write()
      end
      if vim.bo[buf].modified then return end
    elseif choice == 2 then
      discard = true
    else
      return
    end
  end

  -- 取消或保存失败时保留对比；确认关闭后先移除配对的磁盘快照。
  require("config.disk").close_for(buf)

  -- 每个窗口优先返回自己的上一个文件，否则选最近使用的缓冲区。
  local fallback
  for _, info in ipairs(vim.fn.getbufinfo { buflisted = 1 }) do
    if info.bufnr ~= buf and (not fallback or info.lastused > fallback.lastused) then
      fallback = info
    end
  end
  local replacement = fallback and fallback.bufnr or vim.api.nvim_create_buf(true, false)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    local alt = vim.api.nvim_win_call(win, function() return vim.fn.bufnr "#" end)
    local use_alt = alt ~= buf and vim.fn.buflisted(alt) == 1
    vim.api.nvim_win_set_buf(win, use_alt and alt or replacement)
  end

  -- 先移走所有窗口中的目标缓冲区，再执行 :bdelete，避免分屏被一起关掉。
  if vim.fn.buflisted(buf) == 1 then
    vim.cmd.bdelete { args = { tostring(buf) }, bang = discard }
  end
end

-- Space c 关闭当前缓冲区，保留分屏；只剩一个缓冲区时显示空白页。
map("n", "<leader>c", close_buffer, "Close buffer, keep windows")
