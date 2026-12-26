-- 外部修改交给 Neovim 0.13 的 autoread。仅在双方都改过文件时增加对比选项。
local api = vim.api
local map = require "lib.map"

-- 读取磁盘快照，沿用 Neovim 的编码、BOM 和换行检测，不打开第二个真实文件缓冲区。
local function read_disk(copy, path)
  api.nvim_buf_call(copy, function()
    vim.cmd("silent noautocmd keepalt read ++edit " .. vim.fn.fnameescape(path))
    -- :read 在空缓冲区的首行之后插入内容。
    api.nvim_buf_set_lines(copy, 0, 1, false, {})
  end)
  api.nvim_buf_set_name(copy, ("disk://%d/%s"):format(copy, vim.fs.basename(path)))
  local bo = vim.bo[copy]
  bo.bufhidden = "wipe"
  bo.modifiable = false
  bo.readonly = true
  -- 在快照侧只退出对比。原生 diffopt 的 closeoff 会让编辑窗口退出对比。
  map("n", { "q", "<leader>c" }, "<Cmd>close<CR>", "Close disk comparison", copy)
end

-- 左侧磁盘快照，右侧保留未保存的编辑。再次查看时刷新快照，不叠加分屏。
local function show(buf, copy)
  local target, left, comparing
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if api.nvim_win_get_config(win).relative == "" then
      local shown = api.nvim_win_get_buf(win)
      if shown == buf and (not target or win == api.nvim_get_current_win()) then target = win end
      if vim.wo[win].diff then
        comparing = true
        if vim.b[shown].disk_source == buf then left = win end
      end
    end
  end

  -- 后台文件或已有其他对比时，另开标签页，避免把无关的文件放入同一组 diff。
  if not target or (comparing and not left) then
    vim.cmd("tab sbuffer " .. buf)
    left = nil
  else
    api.nvim_set_current_win(target)
  end
  if left then
    api.nvim_win_set_buf(left, copy)
  else
    left = api.nvim_open_win(copy, false, { split = "left", win = 0 })
  end
  -- 换掉快照会重置左侧窗口的 diff 选项。
  api.nvim_win_call(left, function() vim.cmd.diffthis() end)
  if not vim.wo.diff then vim.cmd.diffthis() end
  vim.cmd.diffupdate()
end

local function compare(buf)
  if not api.nvim_buf_is_loaded(buf) then return end
  local path = api.nvim_buf_get_name(buf)
  local stat = vim.uv.fs_stat(path)
  if
    vim.bo[buf].buftype ~= ""
    or not stat
    or stat.type ~= "file"
    or vim.fn.filereadable(path) == 0
  then
    return vim.notify("No readable file on disk", vim.log.levels.WARN)
  end
  local copy = api.nvim_create_buf(false, true)
  local ok, err = pcall(function()
    read_disk(copy, path)
    vim.b[copy].disk_source = buf
    show(buf, copy)
  end)
  if not ok then
    if api.nvim_buf_is_valid(copy) then api.nvim_buf_delete(copy, { force = true }) end
    vim.notify("Cannot compare with disk\n" .. tostring(err), vim.log.levels.ERROR)
  end
end

-- 手动对比磁盘上的最新版本，适用于 Git 仓库内外的普通文件。
map(
  "n",
  "<leader>bd",
  function() compare(api.nvim_get_current_buf()) end,
  "Diff buffer against disk"
)

-- 删除、权限变化等仍使用原生提示。回车或 Esc 默认保留编辑，不写入磁盘。
api.nvim_create_autocmd("FileChangedShell", {
  callback = function(event)
    if vim.v.fcs_reason ~= "conflict" or vim.bo[event.buf].buftype ~= "" then
      vim.v.fcs_choice = "ask"
      return
    end
    local name = vim.fn.fnamemodify(api.nvim_buf_get_name(event.buf), ":~:.")
    local choice = vim.fn.confirm(
      name .. " changed on disk and has unsaved edits.",
      "&Keep edits\n&Reload disk (discard edits)\n&Diff",
      1
    )
    -- 撤销到上次保存的位置也会清除 modified，磁盘上的冲突仍然存在。
    vim.b[event.buf].disk_conflict = true
    vim.v.fcs_choice = choice == 2 and "reload" or ""
    -- FileChangedShell 期间不能切换缓冲区，目标也不一定是当前文件。
    if choice == 3 then vim.schedule(function() compare(event.buf) end) end
  end,
})

-- 只有实际重新读取或保存了当前文件，才能确认冲突已经处理。
api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
  callback = function(event)
    if event.match == api.nvim_buf_get_name(event.buf) then vim.b[event.buf].disk_conflict = nil end
  end,
})

-- 同一份编辑可能在多个标签页对比，只关闭它自己的快照。
local function close_for(buf)
  for _, win in ipairs(api.nvim_list_wins()) do
    if vim.b[api.nvim_win_get_buf(win)].disk_source == buf then api.nvim_win_close(win, false) end
  end
end

return { close_for = close_for }
