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

-- 单独关闭时，各窗口优先返回自己的上一个文件，否则选最近使用的缓冲区。
local function previous(win, buf)
  local alt = vim.api.nvim_win_call(win, function() return vim.fn.bufnr "#" end)
  if alt ~= buf and vim.fn.buflisted(alt) == 1 then return alt end
  local fallback
  for _, info in ipairs(vim.fn.getbufinfo { buflisted = 1 }) do
    if info.bufnr ~= buf and (not fallback or info.lastused > fallback.lastused) then
      fallback = info
    end
  end
  return fallback and fallback.bufnr
end

-- 分批确认和关闭。先征求所有决定，取消时还没有写入或丢弃任何修改。
local function prepare(targets)
  local saves, discard = {}, {}
  for _, buf in ipairs(targets) do
    -- 锁定窗口不能换文件，提前停止，避免只关闭一部分。
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
      if vim.wo[win].winfixbuf then
        vim.notify("Buffer is locked in a window (winfixbuf)", vim.log.levels.WARN)
        return
      end
    end
    if vim.bo[buf].modified then
      local name = vim.api.nvim_buf_get_name(buf)
      local label = name == "" and ("[No Name] #" .. buf) or vim.fn.fnamemodify(name, ":~:.")
      local choice =
        vim.fn.confirm("Save changes to " .. label .. "?", "&Save\n&Discard\n&Cancel", 3)
      if choice == 1 then
        -- 无名文件也可以在后台保存，#、% 等字符按文件名原样处理。
        local path
        if name == "" then
          path = vim.fn.input("Save as: ", "", "file")
          if path == "" then return end
          path = vim.fs.abspath(path)
        end
        table.insert(saves, { buf = buf, path = path })
      elseif choice == 2 then
        -- 只允许丢弃确认过的版本，保存其他文件时的自动命令可能再次改动它。
        discard[buf] = vim.b[buf].changedtick
      else
        return
      end
    end
  end
  for _, save in ipairs(saves) do
    vim.api.nvim_buf_call(save.buf, function()
      if save.path then
        vim.cmd.saveas { args = { save.path }, magic = { file = false } }
      else
        vim.cmd.write()
      end
    end)
  end
  -- 写入被取消或自动命令产生新修改时，保留所有窗口和缓冲区。
  for _, buf in ipairs(targets) do
    if vim.bo[buf].modified and discard[buf] ~= vim.b[buf].changedtick then
      vim.notify("Buffers kept: unsaved changes remain", vim.log.levels.WARN)
      return
    end
  end
  return discard
end

-- 批量操作只处理文件栏里的普通缓冲区，跳过侧栏、终端和其他工具窗口。
local function close(scope)
  local current = vim.api.nvim_get_current_buf()
  local targets = {}
  if scope == "current" then
    targets = { current }
  else
    if scope == "others" then
      -- 聚焦 Neo-tree 时，保留顶部文件栏选中的文件。
      current = vim.api.nvim_win_get_buf(require("ui.tabline").editor())
      if vim.bo[current].buftype ~= "" or not vim.bo[current].buflisted then return end
    end
    for _, info in ipairs(vim.fn.getbufinfo { buflisted = 1 }) do
      -- windows 包含所有标签页，其他标签页正在显示的文件也要保留。
      local include = scope == "all"
        or (scope == "others" and info.bufnr ~= current)
        or (scope == "hidden" and #info.windows == 0)
      if include and vim.bo[info.bufnr].buftype == "" then table.insert(targets, info.bufnr) end
    end
  end
  if #targets == 0 then return end
  local discard = prepare(targets)
  if not discard then return end

  -- 先移走各窗口中的目标缓冲区，再执行 :bdelete，避免连同分屏一起关闭。
  local replacement = scope == "others" and current or nil
  for _, buf in ipairs(targets) do
    if vim.api.nvim_buf_is_valid(buf) then
      require("config.disk").close_for(buf)
      for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        -- 全部关闭后，所有原有编辑窗口共用同一个空白页。
        local next_buf = scope == "current" and previous(win, buf) or replacement
        if not next_buf then
          next_buf = vim.api.nvim_create_buf(true, false)
          replacement = next_buf
        end
        vim.api.nvim_win_set_buf(win, next_buf)
      end
      if vim.fn.buflisted(buf) == 1 then
        local force = discard[buf] ~= nil and discard[buf] == vim.b[buf].changedtick
        vim.cmd.bdelete { args = { tostring(buf) }, bang = force }
      end
    end
  end
end

-- 关闭当前文件，保留分屏；只剩一个文件时显示空白页。
map("n", "<leader>c", function() close "current" end, "Close buffer, keep windows")
-- 只保留当前文件，其他编辑窗口也切换到它。
map("n", "<leader>bc", function() close "others" end, "Close other buffers")
-- 关闭全部文件，保留 Neovim 和窗口布局。
map("n", "<leader>bC", function() close "all" end, "Close all buffers")
-- 只清理未在任何窗口中显示的文件。
map("n", "<leader>bh", function() close "hidden" end, "Close hidden buffers")
-- 重命名当前文件，沿用文件树的语言服务引用更新逻辑。
map("n", "<leader>br", function() require("languages.file_rename").current() end, "Rename file")
