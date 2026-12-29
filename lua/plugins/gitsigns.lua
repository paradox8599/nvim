-- Git 行级改动。空启动和只编辑仓库外文件时不加载 Gitsigns。
local api = vim.api

-- 当前版本即使 git apply 失败也可能发出 GitSignsChanged。核对插件重新读取的
-- 索引对象后，再按未暂存行数的变化区分方向；不另外运行 Git。
local function unstaged(buf)
  local s = vim.b[buf].gitsigns_status_dict
  if s and s.added then return s.added + s.changed + s.removed end
end

vim.api.nvim_create_autocmd("User", {
  pattern = "GitSignsChanged",
  callback = function(e)
    local buf = vim.fn.bufnr(e.data.file)
    local cache = package.loaded["gitsigns.cache"]
    local entry = cache and cache.cache and cache.cache[buf]
    if not (entry and entry.git_obj) then return end
    local previous = entry.git_obj.object_name
    local before, tick = unstaged(buf), vim.b[buf].changedtick
    vim.defer_fn(function()
      if cache.cache[buf] ~= entry or not vim.api.nvim_buf_is_loaded(buf) then return end
      if entry.git_obj.object_name == previous then
        return require("ui.feedback").brief "Git index change not confirmed"
      end
      local after = unstaged(buf)
      local text = "Git index updated"
      if before and after and before ~= after and tick == vim.b[buf].changedtick then
        text = after < before and "Hunk staged" or "Hunk unstaged"
      end
      require("ui.feedback").brief(text)
    end, 250)
  end,
})

-- 只标记这次新开的对比窗口。合并冲突时，Gitsigns 会在原文件两侧各开一个。
local function open_diff()
  local source, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local tab = api.nvim_get_current_tabpage()
  local before = api.nvim_tabpage_list_wins(tab)
  require("gitsigns").diffthis(nil, { vertical = true, split = "aboveleft" }, function(err)
    if err then return vim.notify(tostring(err), vim.log.levels.ERROR) end
    if not api.nvim_tabpage_is_valid(tab) then return end
    for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
      if vim.wo[win].diff and not vim.tbl_contains(before, win) then
        local copy = api.nvim_win_get_buf(win)
        if vim.startswith(api.nvim_buf_get_name(copy), "gitsigns://") then
          vim.w[win].git_diff = { source = source, buf = buf, copy = copy }
        end
      end
    end
  end)
end

local function close_diff()
  local current = api.nvim_get_current_win()
  local side = vim.w.git_diff
  local source = side and side.copy == api.nvim_get_current_buf() and side.source or current
  local copies = {}
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    local pair = vim.w[win].git_diff
    if
      pair
      and pair.source == source
      and vim.wo[win].diff
      and api.nvim_win_get_buf(win) == pair.copy
      and api.nvim_win_is_valid(source)
      and api.nvim_win_get_buf(source) == pair.buf
    then
      table.insert(copies, win)
    end
  end
  if #copies == 0 then return false end

  for _, win in ipairs(copies) do
    -- 暂存区一侧也能编辑，保留原生保存、丢弃和取消提示。
    vim.cmd.close { count = vim.fn.win_id2win(win), mods = { confirm = true } }
    if api.nvim_win_is_valid(win) then return true end
  end
  api.nvim_set_current_win(source)
  if vim.wo.diff then vim.cmd.diffoff() end
  return true
end

-- 只给 Gitsigns 接管的缓冲区绑定快捷键，保留 Neo-tree 自己的改动导航。
local function on_attach(buf)
  local map = require "lib.map"
  local gs = require "gitsigns"

  -- 在当前文件的未暂存改动块之间跳转。
  map("n", "]g", function() gs.nav_hunk "next" end, "Next Git hunk", buf)
  map("n", "[g", function() gs.nav_hunk "prev" end, "Previous Git hunk", buf)
  map({ "x", "o" }, "ig", gs.select_hunk, "Git hunk", buf)
  -- 在正文中预览当前改动块。
  map("n", "<leader>gp", gs.preview_hunk_inline, "Preview Git hunk", buf)
  -- 左侧暂存区，右侧当前文件。使用原生逐字符对比，保留 gp 的局部预览。
  map("n", "<leader>gd", open_diff, "Diff file against Git index", buf)
  -- 查看当前行的提交和作者。
  map("n", "<leader>gb", gs.blame_line, "Blame current line", buf)

  -- 暂存或取消暂存当前改动块，可视模式只处理选中的行。
  map("n", "<leader>gs", gs.stage_hunk, "Stage or unstage Git hunk", buf)
  map("x", "<leader>gs", ":Gitsigns stage_hunk<CR>", "Stage or unstage selected lines", buf)
  -- 按暂存区内容还原当前改动块或选中的行。
  map("n", "<leader>gr", gs.reset_hunk, "Reset Git hunk", buf)
  map("x", "<leader>gr", ":Gitsigns reset_hunk<CR>", "Reset selected lines", buf)

  -- 大写 R 还原整个缓冲区的未暂存改动，默认取消，不自动写盘。
  map("n", "<leader>gR", function()
    local prompt = "Reset all unstaged changes in " .. vim.fn.expand "%:t" .. "?"
    if vim.fn.confirm(prompt, "&Reset\n&Cancel", 2) == 1 then gs.reset_buffer() end
  end, "Reset all unstaged changes in buffer", buf)
end

-- 按文件路径向上查找 .git，兼容普通仓库和 worktree。
vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "BufFilePost" }, {
  callback = function(event)
    if vim.bo[event.buf].buftype ~= "" or event.file == "" then return end
    if not vim.fs.root(event.buf, ".git") then return end

    -- 跳过插件的默认初始化，让首次打开的文件也能收到 on_attach 回调。
    require("gitsigns").setup {
      -- 用内置差异计算，避免外部 diff 在文件末尾新增空行时错位。
      diff_opts = { internal = true },
      -- 仅在插件开始跟踪文件后启用快捷键。
      on_attach = on_attach,
    }
    -- 后续文件由插件自行跟踪，无需重复检查仓库路径。
    return true
  end,
})

return { close_diff = close_diff }
