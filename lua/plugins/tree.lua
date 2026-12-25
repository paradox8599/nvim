-- 侧栏文件树。首次使用时加载 Neo-tree 和依赖，目录参数仍交给 Neovim。
local map = require "lib.map"

-- h 收起展开的目录，否则只移动到父节点。
local function left(state)
  local node = state.tree:get_node()
  if node:has_children() and node:is_expanded() then
    state.commands.toggle_node(state)
  elseif node:get_parent_id() then
    require("neo-tree.ui.renderer").focus_node(state, node:get_parent_id())
  end
end

-- l 展开目录，再按进入第一个子项；在文件上直接打开。
local function right(state)
  local node = state.tree:get_node()
  if node.type == "directory" and node:is_expanded() then
    local first = node:get_child_ids()[1]
    if first then require("neo-tree.ui.renderer").focus_node(state, first) end
  else
    state.commands.open(state)
  end
end

-- 用系统默认应用打开文件或目录。
local function system_open(state)
  local path = state.tree:get_node().path
  if path then vim.ui.open(path) end
end

-- 选择文件名、路径或 URI，复制到系统剪贴板。
local function copy_path(state)
  local path = state.tree:get_node().path
  if not path then return end
  local modify = vim.fn.fnamemodify
  local choices = {
    { "Name", modify(path, ":t") },
    { "Stem", modify(path, ":t:r") },
    { "Extension", modify(path, ":e") },
    { "Relative", modify(path, ":.") },
    { "Home", modify(path, ":~") },
    { "Absolute", path },
    { "URI", vim.uri.from_fname(path) },
  }
  choices = vim.tbl_filter(function(item) return item[2] ~= "" end, choices)
  vim.ui.select(choices, {
    prompt = "Copy to clipboard:",
    format_item = function(item) return item[1] .. ": " .. item[2] end,
  }, function(item)
    if item then vim.fn.setreg("+", item[2]) end
  end)
end

-- 让 Git 列出新目录中的文件，同时保留对整目录忽略规则的处理。
local function list_untracked_files(event)
  local args = event.status_args
  -- 保留首次快速扫描，只查询已跟踪文件。此时 Git 不支持 --ignored=matching。
  if vim.tbl_contains(args, "--untracked-files=no") then return end
  for i, arg in ipairs(args) do
    if arg == "--untracked-files=normal" then
      args[i] = "--untracked-files=all"
    elseif arg == "--ignored=traditional" then
      -- 像 node_modules/ 这样被整体忽略的目录只列目录名。
      args[i] = "--ignored=matching"
    end
  end
end

-- 按文件树顺序循环跳转。Neo-tree 3.x 默认跳过未跟踪文件，且根节点可能查不到仓库。
local function jump(state, step)
  local trees = require("neo-tree.git").worktrees
  local repo = trees[state.path]
  for parent in vim.fs.parents(state.path) do
    if repo then break end
    repo = trees[parent]
  end
  -- 首次异步扫描完成前，仓库可能还没有状态数据。
  if not repo or not repo.status then return end

  -- 复用文件树已有的 Git 状态，不为每次跳转启动 Git 进程。
  local current = state.tree:get_node():get_id()
  local paths = { current }
  for path, status in pairs(repo.status) do
    if status ~= "!" and path ~= current and vim.fs.relpath(state.path, path) then
      table.insert(paths, path)
    end
  end
  paths = require("neo-tree.utils").sort_by_tree_display(paths)
  local index = vim.fn.index(paths, current)
  for offset = 1, #paths - 1 do
    local path = paths[(index + offset * step) % #paths + 1]
    if vim.fn.filereadable(path) == 1 then
      if state.tree:get_node(path) then
        require("neo-tree.ui.renderer").focus_node(state, path)
      else
        require("neo-tree.sources.filesystem").navigate(state, state.path, path, nil, false)
      end
      return
    end
  end
end

-- Git 状态徽标：字母表示改动类型，未保存编辑另用 。
-- 若换回旧版图标，将这组值替换为：
--   added = "", deleted = "", modified = "", renamed = "➜",
--   untracked = "★", ignored = "◌", conflict = ""
-- 旧版还显示 staged = "✓"、unstaged = "✗"，这里合并为每个文件一枚徽标。
local git_symbols = {
  added = "A",
  deleted = "D",
  modified = "M",
  renamed = "R",
  untracked = "?",
  ignored = "I",
  conflict = "!",
}

local git_highlights = {
  added = "NeoTreeGitAdded",
  deleted = "NeoTreeGitDeleted",
  modified = "NeoTreeGitModified",
  renamed = "NeoTreeGitRenamed",
  untracked = "NeoTreeGitUntracked",
  ignored = "NeoTreeGitIgnored",
  conflict = "NeoTreeGitConflict",
}

-- 工作区改动优先于暂存区改动，再映射为字母徽标的类别。
local function change_kind(code)
  if code == "D" then return "deleted" end
  if code == "R" then return "renamed" end
  if code == "A" or code == "C" then return "added" end
  return "modified"
end

-- 每个节点只显示一枚状态徽标，暂存状态交给 Git 视图和 Gitsigns。
local function git_status(config, node, state)
  if node.type == "message" then return {} end
  if node.type == "directory" and config.hide_when_expanded and node:is_expanded() then
    return {}
  end
  local status =
    require("neo-tree.git").find_existing_status_code(node.path, state.git_base_by_worktree)
  if not status then return {} end
  if type(status) == "table" then status = status[1] end

  local kind
  if status == "?" then
    kind = "untracked"
  elseif status == "!" then
    kind = "ignored"
  else
    local x, y = status:sub(1, 1), status:sub(2, 2)
    if require("neo-tree.git.parser").status_code_is_conflict(x, y) then
      kind = "conflict"
    else
      kind = change_kind(y ~= "" and y ~= "." and y or x)
    end
  end

  local symbol = git_symbols[kind]
  if vim.fn.strchars(symbol) == 1 then symbol = symbol .. " " end
  return { text = symbol, highlight = git_highlights[kind] }
end

-- 只覆盖文件图标，目录和选中标记由 Neo-tree 合并默认配置。
local file_icons = {
  ---@param icon neotree.Render.Node
  ---@param node neotree.FileNode
  provider = function(icon, node)
    if node.type == "file" then
      icon.text, icon.highlight = require("mini.icons").get("file", node.name)
    end
  end,
}

-- 第一次打开后复用命令模块，避免重复初始化。
local command
local function tree(toggle)
  if not command then
    vim.pack.add {
      "https://github.com/nvim-lua/plenary.nvim",
      "https://github.com/MunifTanjim/nui.nvim",
      { src = "https://github.com/nvim-neo-tree/neo-tree.nvim", version = vim.version.range "3.x" },
    }
    local rename = require "languages.file_rename"
    require("neo-tree").setup {
      -- 关闭最后一个编辑窗口时一并关闭侧栏。
      close_if_last_window = true,
      -- 重新聚焦时保留上次使用的视图。
      default_source = "last",
      event_handlers = {
        -- 补全未跟踪文件，供 ]g 和 [g 直接使用。
        { event = "before_git_status", handler = list_untracked_files },
        -- r 重命名和 m 移动共用同一套引用更新逻辑。
        { event = "before_file_rename", handler = rename.before },
        { event = "file_renamed", handler = rename.after },
        { event = "before_file_move", handler = rename.before },
        { event = "file_moved", handler = rename.after },
      },
      -- 视图选择器由顶部文件栏绘制，侧栏内不再占用一行。
      source_selector = {
        winbar = false,
        content_layout = "center",
        -- 侧栏过窄时用省略号截断标签。
        truncation_character = "…",
        sources = {
          { source = "filesystem", display_name = "File" },
          { source = "buffers", display_name = "Bufs" },
          { source = "git_status", display_name = "Git" },
        },
      },
      -- 文件图标与顶部文件栏共用 mini.icons；未保存编辑沿用旧版圆点。
      default_component_configs = {
        icon = file_icons,
        modified = { symbol = "" },
      },
      -- 给自定义操作命名，帮助和按键提示都能识别，避免显示空白或通用移动说明。
      commands = {
        collapse_or_focus_parent = left,
        open_or_focus_first_child = right,
        open_in_default_app = system_open,
        copy_name_or_path = copy_path,
        next_changed_file = function(state) jump(state, 1) end,
        previous_changed_file = function(state) jump(state, -1) end,
      },
      window = {
        -- 沿用原侧栏宽度。
        width = 30,
        mappings = {
          -- 空格留给全局 Leader，取消默认的展开/折叠。
          ["<space>"] = "none",
          -- 左右移动和展开目录。
          h = "collapse_or_focus_parent",
          l = "open_or_focus_first_child",
          -- 前后循环切换视图。
          ["[b"] = "prev_source",
          ["]b"] = "next_source",
          -- 系统默认应用打开当前项。
          O = "open_in_default_app",
          ["<S-CR>"] = "open_in_default_app",
          -- 选择要复制的路径格式。
          Y = "copy_name_or_path",
        },
      },
      -- 文件树、缓冲区和 Git 视图共用同一套状态徽标。
      buffers = { components = { git_status = git_status } },
      git_status = { components = { git_status = git_status } },
      filesystem = {
        components = { git_status = git_status },
        -- 不接管 :edit 目录。
        hijack_netrw_behavior = "disabled",
        -- 侧栏跟随当前编辑的文件。
        follow_current_file = { enabled = true },
        -- 外部修改文件时自动刷新。
        use_libuv_file_watcher = true,
        -- 隐藏点文件和被 Git 忽略的文件，但保留环境配置。
        filtered_items = {
          hide_dotfiles = true,
          hide_gitignored = true,
          always_show = { ".env" },
          always_show_by_pattern = { ".env.*" },
        },
        -- 下一个 / 上一个 Git 改动文件，包括未跟踪文件。
        window = {
          mappings = {
            ["]g"] = "next_changed_file",
            ["[g"] = "previous_changed_file",
          },
        },
      },
    }
    command = require "neo-tree.command"
  end
  command.execute { toggle = toggle }
end

-- 打开或关闭侧栏。
map("n", "<leader>e", function() tree(true) end, "Toggle Neo-tree")
-- 在侧栏和上一个编辑窗口之间切换，侧栏关闭时先打开。
map("n", "<leader>o", function()
  if vim.bo.filetype == "neo-tree" then
    vim.cmd.wincmd "p"
  else
    tree(false)
  end
end, "Focus Neo-tree or previous window")
