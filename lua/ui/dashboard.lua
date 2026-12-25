-- 空启动时显示 Snacks Dashboard。直接打开文件或目录时不加载 Snacks。
if vim.fn.argc(-1) > 0 then return end

-- 当前目录排在首位。其他项目按最近访问顺序分组，Git 仓库之外按所在目录分组。
local function recent(snacks)
  local cwd = vim.fs.normalize(vim.fn.getcwd())
  local repo = snacks.git.get_root(cwd)
  local order, groups = {}, {}
  for file in snacks.dashboard.oldfiles() do
    local dir = vim.fs.dirname(file)
    local root = snacks.git.get_root(dir)
    -- 从仓库子目录启动时优先列出该目录；从主目录启动时仍区分下面的独立仓库。
    if root == repo and vim.fs.relpath(cwd, file) then root = cwd end
    root = root or dir
    if not groups[root] then
      local group = { root = root, current = root == cwd, files = {} }
      groups[root] = group
      table.insert(order, group.current and 1 or #order + 1, group)
    end
    table.insert(groups[root].files, file)
  end
  return order
end

-- 路径过长时先缩写目录，再按显示宽度保留末尾，避免截断中文字符。
local function fit(path, width)
  if vim.api.nvim_strwidth(path) <= width then return path end
  path = vim.fn.pathshorten(path)
  if vim.api.nvim_strwidth(path) <= width then return path end
  path = vim.fn.strcharpart(path, math.max(0, vim.fn.strchars(path) - width + 1))
  while vim.api.nvim_strwidth(path) >= width do
    path = vim.fn.strcharpart(path, 1)
  end
  return "…" .. path
end

-- 文件只显示项目内的相对路径，图标和打开操作仍使用完整路径。
local function filename(item, ctx)
  local path = fit(item.relative, ctx.width)
  local dir, name = path:match "^(.*[/\\])([^/\\]+)$"
  if not dir then return { path, hl = "file" } end
  return { { dir, hl = "dir" }, { name, hl = "file" } }
end

-- 每次调整窗口只重新排版，不重复查找项目根目录。
local function sections(snacks)
  local groups = recent(snacks)
  local previous = 0
  return function(dashboard)
    local size = dashboard:size()
    local width = math.min(60, math.max(20, size.width - 2))
    dashboard.opts.width = width
    -- 保留 NEOVIM 字符画和两行间距，窗口放不下时改用单行标题。
    local full = size.width >= 50 and size.height >= 14
    local header = full and { section = "header" } or { header = "NEOVIM", padding = 1 }
    local rows = size.height - (full and 8 or 2) - 1
    local files = { title = "Recent Files" }
    local count = 0
    for _, group in ipairs(groups) do
      local gap = count > 0 and 1 or 0
      -- 分组标题下面至少放一个文件。数字键跨项目连续编号。
      if rows < gap + 2 or count == 9 then break end
      local label = group.current and "Current" or nil
      table.insert(files, {
        title = fit(vim.fn.fnamemodify(group.root, ":~"), width - (label and 10 or 2)),
        label = label,
        indent = 2,
        padding = { 0, gap },
      })
      rows = rows - gap - 1
      local limit = math.min(#group.files, group.current and 5 or 3, rows, 9 - count)
      for j = 1, limit do
        local file = group.files[j]
        table.insert(files, {
          file = file,
          relative = vim.fs.relpath(group.root, file) or file,
          icon = "file",
          indent = 4,
          autokey = true,
          action = function() vim.cmd.edit { args = { file }, magic = { file = false } } end,
        })
      end
      count, rows = count + limit, rows - limit
    end
    -- Snacks 会重绑可见项，窗口缩小后还需移除消失的数字键。
    for key = count + 1, previous do
      vim.keymap.del("n", tostring(key), { buffer = dashboard.buf })
    end
    previous = count
    return { header, count > 0 and files or nil }
  end
end

-- 等待启动命令和标准输入处理完毕，跳过无界面和已有内容的窗口。
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    if #vim.api.nvim_list_uis() == 0 or vim.bo.modified or vim.api.nvim_buf_get_name(0) ~= "" then
      return
    end

    local snacks = require "plugins.snacks"
    snacks.config.dashboard = { sections = sections(snacks), formats = { file = filename } }
    snacks.dashboard.setup()
    -- 仅在首页覆盖 Snacks 默认的关闭缓冲区操作，正文里的 q 仍用于录制宏。
    if vim.bo.filetype == "snacks_dashboard" then
      local map = require "lib.map"
      map("n", "q", "<Cmd>confirm qall<CR>", "Quit Neovim", 0)
    end
  end,
})
