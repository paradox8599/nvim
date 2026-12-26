-- 底部状态栏：模式、Git、文件信息、诊断、LSP 与位置都在同一条主题背景上。
-- 布局沿用 ../nvim 的 AstroUI 风格，用留白和少量强调色分段，不画分隔符。

local c = require "ui.colors"
local paint = require("lib.color").set
local file_icons = require "plugins.icons"
local diagnostic_specs = require("ui.diagnostics").levels

local M = {}

local icons = {
  branch = "",
  git_add = "",
  git_change = "",
  git_delete = "",
  lsp = "",
  env = "",
  macro = "",
  search = "",
}

-- 补全等子模式共用同一标记，避免每次切换时重绘。
local modes, mode_colors = {}, {}
local function mode(label, color, keys)
  local info = { text = " " .. label .. " ", group = "StatusMode" .. label:gsub("-", "") }
  mode_colors[info.group] = color
  for _, key in ipairs(keys) do
    modes[key] = info
  end
end
mode("NORMAL", c.blue, { "n", "niI", "niR", "niV" })
mode("OP", c.blue, { "no", "nov", "noV", "no\22", "noC" })
mode("INSERT", c.green, { "i", "ic", "ix" })
mode("VISUAL", c.mauve, { "v", "vs" })
mode("V-LINE", c.mauve, { "V", "Vs" })
mode("V-BLOCK", c.mauve, { "\22", "\22s" })
mode("V-REPLACE", c.red, { "Rv", "Rvc", "Rvx" })
mode("SELECT", c.pink, { "s", "S", "\19" })
mode("REPLACE", c.red, { "R", "Rc", "Rx" })
mode("COMMAND", c.yellow, { "c", "cv", "ce" })
mode("PROMPT", c.yellow, { "r", "rm", "r?" })
mode("TERM", c.peach, { "t", "nt", "ntT" })
mode("SHELL", c.peach, { "!" })

local function mode_info(key) return modes[key] or modes[key:sub(1, 1)] or modes.n end

-- 背景统一使用 Mocha mantle。文件图标沿用 mini.icons 的配色。
local function colors()
  local function part(name, fg, bold) paint("Status" .. name, fg, c.mantle, bold) end
  part("Line", c.text)
  part("Branch", c.mauve, true)
  part("Muted", c.overlay2)
  part("LSP", c.overlay2)
  part("GitAdd", c.green, true)
  part("GitChange", c.peach, true)
  part("GitDelete", c.red, true)
  part("Env", c.yellow, true)
  part("Scroll", c.yellow)
  part("Search", c.text)
  part("Macro", c.red, true)
  for group, bg in pairs(mode_colors) do
    paint(group, c.base, bg, true)
  end
  for _, item in ipairs(diagnostic_specs) do
    part("Diag" .. item.name, item.status or item.color)
  end
  part("FileIcon", c.overlay2)
  for _, name in ipairs {
    "Azure",
    "Blue",
    "Cyan",
    "Green",
    "Grey",
    "Orange",
    "Purple",
    "Red",
    "Yellow",
  } do
    local group = vim.api.nvim_get_hl(0, { name = "MiniIcons" .. name, link = false })
    part("FileIcon" .. name, group.fg or c.overlay2)
  end
end

local strwidth = vim.api.nvim_strwidth

-- 按显示列数截断。章节路径从左侧省略，始终优先保留当前标题。
local function truncate(text, limit, keep_end)
  if limit <= 0 then return "" end
  if strwidth(text) <= limit then return text end
  local room = limit - strwidth "…"
  if room < 0 then return "" end
  local count = vim.fn.strchars(text, true)
  local function part(n) return vim.fn.strcharpart(text, keep_end and count - n or 0, n, true) end
  -- 二分查找能放下的字符数，合并组合字符，避免切开重音等附加符号。
  local lo, hi = 0, math.min(room, count)
  while lo < hi do
    local mid = math.ceil((lo + hi) / 2)
    if strwidth(part(mid)) <= room then
      lo = mid
    else
      hi = mid - 1
    end
  end
  return keep_end and "…" .. part(lo) or part(lo) .. "…"
end

-- Markdown 用标题路径代替文件类型，其余文件沿用文件类型或文件名。
local function heading_text()
  if vim.bo.buftype == "" and vim.bo.filetype == "markdown" and vim.b.ts_highlight then
    local ok, path = pcall(function() return require("languages.markdown_headings").path() end)
    if ok and type(path) == "string" and path ~= "" then
      local text = path:gsub("^%s*›%s*", ""):gsub("%s*›%s*", "  "):gsub("%s+$", "")
      if text ~= "" then return text, true end
    end
  end
  local filetype = vim.bo.filetype
  if filetype ~= "" then return filetype end
  local name = vim.fn.expand "%:t"
  return name ~= "" and name or "No Name"
end

local function env_name()
  local venv = vim.env.VIRTUAL_ENV
  if venv and venv ~= "" then
    venv = venv:gsub([[[/\\]+$]], "")
    local parts = vim.split(venv, [[[/\\]+]])
    local name = parts[#parts] or ""
    if #parts > 1 and vim.tbl_contains({ "env", ".env", "venv", ".venv" }, name) then
      name = parts[#parts - 1]
    end
    if name ~= "" then return name end
  end
  local conda = vim.env.CONDA_DEFAULT_ENV
  if conda and conda ~= "" and conda ~= "base" then return conda end
end

-- 原生计数在普通移动后可能仍指向上一次匹配。位置或搜索条件变化时才重新统计。
local last_search
function M.search_count()
  if vim.v.hlsearch == 0 or vim.bo.buftype ~= "" then
    last_search = nil
    return ""
  end
  if vim.fn.mode():find "^[icR]" then return "" end
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local key = {
    vim.api.nvim_get_current_buf(),
    vim.b.changedtick,
    vim.fn.getreg "/",
    row,
    col,
    vim.o.ignorecase,
    vim.o.smartcase,
    vim.o.maxsearchcount,
  }
  if last_search and vim.deep_equal(key, last_search.key) then
    return last_search.text, last_search.exact
  end

  local ok, count = pcall(vim.fn.searchcount, { recompute = true, timeout = 10 })
  local text = ""
  if ok and count.incomplete == 1 then
    text = "?/??"
  elseif ok and count.total and count.total > 0 then
    local function display(n) return n > count.maxcount and ">" .. count.maxcount or n end
    local total = count.incomplete == 2 and (">" .. count.maxcount) or display(count.total)
    text = ("%s/%s"):format(display(count.current), total)
  end
  last_search = { key = key, text = text, exact = ok and count.exact_match == 1 }
  return text, last_search.exact
end

local function search_text()
  local count = M.search_count()
  return count ~= "" and icons.search .. " " .. count or ""
end

local function lsp_names()
  local names, seen = {}, {}
  for _, client in ipairs(vim.lsp.get_clients { bufnr = vim.api.nvim_get_current_buf() }) do
    local name = client.name
    if name and name ~= "" and not seen[name] then
      seen[name] = true
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return table.concat(names, ", ")
end

-- 文本只在这里转义一次；宽度按屏幕列数计算，不包含高亮指令。
local function seg(group, text)
  if text == "" then return nil end
  return { text = "%#" .. group .. "#" .. text:gsub("%%", "%%%%"), width = strwidth(text) }
end

local function space(n) return "%#StatusLine#" .. string.rep(" ", n) end

-- 忽略隐藏的段，只在相邻可见段之间插入间距。
local function join(gap, ...)
  local out, width = {}, 0
  for i = 1, select("#", ...) do
    local item = select(i, ...)
    if item then
      out[#out + 1] = item.text
      width = width + item.width
    end
  end
  if #out == 0 then return nil end
  return { text = table.concat(out, space(gap)), width = width + (#out - 1) * gap }
end

local function git_changes()
  local diff = vim.b.gitsigns_status_dict or {}
  local function count(name, icon, n)
    if n and n > 0 then return seg("StatusGit" .. name, icon .. " " .. n) end
  end
  return join(
    1,
    count("Add", icons.git_add, diff.added),
    count("Change", icons.git_change, diff.changed),
    count("Delete", icons.git_delete, diff.removed)
  )
end

local function diagnostics()
  local counts = vim.diagnostic.count(0)
  local items = {}
  for _, item in ipairs(diagnostic_specs) do
    local n = counts[item.sev] or 0
    if n > 0 then items[#items + 1] = seg("StatusDiag" .. item.name, item.icon .. " " .. n) end
  end
  return join(1, unpack(items))
end

local bars = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
local function position()
  local line, last = vim.fn.line ".", vim.fn.line "$"
  local progress = (line - 1) / math.max(1, last - 1)
  local percent = line == 1 and "Top"
    or line == last and "Bot"
    or ("%2d%%"):format(math.floor(progress * 100))
  local index = math.min(#bars, math.floor(progress * #bars) + 1)
  return ("%3d:%d"):format(line, vim.fn.virtcol "."), percent, bars[index]:rep(2)
end

local recording = ""
function M.render(width)
  -- 全局状态栏横跨整屏，不随当前分屏窗口收缩。
  width = width or (vim.o.laststatus == 3 and vim.o.columns or vim.api.nvim_win_get_width(0))
  if width <= 0 then return "" end
  local current = mode_info(vim.fn.mode(1))
  local mode = current.text
  local macro = recording ~= "" and seg("StatusMacro", icons.macro .. " @" .. recording)
  -- 原生录制提示已关。极窄时先保留寄存器，再用剩余列显示模式。
  if macro and width < strwidth(mode) + 2 + macro.width then
    local label = width == 1 and "@" or "@" .. recording
    local available = width - strwidth(label)
    local short = truncate(mode, available)
    local prefix = "%#" .. current.group .. "#" .. short
    return prefix .. space(available - strwidth(short)) .. seg("StatusMacro", label).text
  end

  local badge = seg(current.group, truncate(mode, width))
  if not badge then return space(width) end
  local room = width - badge.width
  -- 每段预留两列间距。按重要程度分配空间，显示顺序由最后的拼接决定。
  local function reserve(n)
    if n + 2 > room then return false end
    room = room - n - 2
    return true
  end
  local function keep(item)
    if item and reserve(item.width) then return item end
  end

  macro = keep(macro)
  local pos, progress, bar = position()
  local ruler = keep(seg("StatusMuted", pos))
  local search = keep(seg("StatusSearch", search_text()))

  -- 标题和分支先预留短标签的空间，确定可用列数后再截断一次。
  local title, is_path = heading_text()
  local glyph, hl = file_icons.get("file", vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t"))
  local icon = seg(hl:gsub("^MiniIcons", "StatusFileIcon"), glyph)
  local file_prefix = icon and icon.width + 1 or 0
  local heading_width = math.min(strwidth(title), is_path and 36 or math.huge)
  local heading_min = math.min(heading_width, 4)
  local show_heading = reserve(file_prefix + heading_min)
  if not show_heading then icon = keep(icon) end
  local trailing = keep(seg(current.group, " "))
  local percent = keep(seg("StatusMuted", progress))
  local scroll = keep(seg("StatusScroll", bar))
  local head = vim.b.gitsigns_head or ""
  local branch_min = math.min(strwidth(head), 4)
  local show_branch = branch_min > 0 and reserve(strwidth(icons.branch) + 1 + branch_min)
  local diag = keep(diagnostics())

  -- 在改动数、语言服务和环境名之前，尽量留出能辨认当前章节的空间。
  if show_heading and is_path then
    local extra = math.min(room, math.min(heading_width, 12) - heading_min)
    heading_min = heading_min + extra
    room = room - extra
  end
  local git = keep(git_changes())
  local function label(group, symbol, name, limit)
    if name and name ~= "" then
      return keep(seg(group, symbol .. " " .. truncate(name, math.max(8, math.floor(limit)))))
    end
  end
  local lsp = label("StatusLSP", icons.lsp, lsp_names(), width * 0.25)
  local env = label("StatusEnv", icons.env, env_name(), math.min(24, width * 0.2))

  local heading, branch
  if show_heading then
    local limit = math.min(heading_width, heading_min + room)
    heading = seg("StatusMuted", truncate(title, limit, is_path))
    room = room + heading_min - heading.width
  end
  if show_branch then
    local name = truncate(head, math.min(32, branch_min + room))
    branch = seg("StatusBranch", icons.branch .. " " .. name)
    room = room + branch_min - strwidth(name)
  end

  local left = join(2, badge, branch, join(1, icon, heading), git, diag)
  local center = join(2, macro, search)
  local right = join(2, lsp, env, ruler, percent, scroll, trailing)
  local result = left.text
  if center then
    local pad = math.floor(room / 2)
    result = result .. space(2 + pad) .. center.text
    room = room - pad
  end
  if right then return result .. space(2 + room) .. right.text end
  return result .. space(room)
end

local function redraw_status()
  if vim.v.vim_did_enter == 1 then vim.cmd.redrawstatus() end
end

local function setup()
  -- 关闭命令行里重复的模式提示和宏录制提示。
  vim.opt.showmode = false
  vim.opt.shortmess:append "q"
  vim.o.statusline = "%{%v:lua.require'ui.statusline'.render()%}"

  local group = vim.api.nvim_create_augroup("Statusline", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = colors })
  -- 原生补全在 i / ic / ix 间切换时会短暂移除输入词，此时强制重绘会让整词闪烁。
  vim.api.nvim_create_autocmd("ModeChanged", {
    group = group,
    callback = function()
      if mode_info(vim.v.event.old_mode) ~= mode_info(vim.v.event.new_mode) then redraw_status() end
    end,
  })
  vim.api.nvim_create_autocmd({
    "BufEnter",
    "BufWinEnter",
    "BufFilePost",
    "FileType",
    "DiagnosticChanged",
    "LspAttach",
    "LspDetach",
  }, { group = group, callback = redraw_status })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "GitSignsUpdate",
    callback = redraw_status,
  })
  vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
    group = group,
    callback = function(event)
      recording = event.event == "RecordingEnter" and vim.fn.reg_recording() or ""
      redraw_status()
    end,
  })

  colors()
end

setup()

return M
