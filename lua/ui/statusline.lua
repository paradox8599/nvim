-- 底部状态栏：模式、Git、文件信息、诊断、LSP 与位置都在同一条主题背景上。
-- 布局沿用 ../nvim 的 AstroUI 风格，用留白和少量强调色分段，不画分隔符。

local rgb = require "lib.color"
local diagnostic_icons = require "ui.diagnostics"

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

-- 模式名称和取色组。多字符模式保留原义，未知组合回退到首个字符。
local mode_specs = {
  { "NORMAL", "Function", { "n", "niI", "niR", "niV" } },
  { "OP", "Function", { "no", "nov", "noV", "no\22", "noC" } },
  { "INSERT", "String", { "i", "ic", "ix" } },
  { "VISUAL", "Keyword", { "v", "vs" } },
  { "V-LINE", "Keyword", { "V", "Vs" } },
  { "V-BLOCK", "Keyword", { "\22", "\22s" } },
  { "V-REPLACE", "ErrorMsg", { "Rv", "Rvc", "Rvx" } },
  { "SELECT", "Special", { "s", "S", "\19" } },
  { "REPLACE", "ErrorMsg", { "R", "Rc", "Rx" } },
  { "COMMAND", "Type", { "c", "cv", "ce" } },
  { "PROMPT", "Type", { "r", "rm", "r?" } },
  { "TERM", "Number", { "t", "nt", "ntT" } },
  { "SHELL", "Number", { "!" } },
}

local modes, mode_groups = {}, {}
for _, spec in ipairs(mode_specs) do
  local info = { label = spec[1], source = spec[2] }
  for _, key in ipairs(spec[3]) do
    modes[key] = info
  end
  mode_groups[#mode_groups + 1] = info
end

local severity = vim.diagnostic.severity
local diagnostic_specs = {
  { sev = severity.ERROR, name = "Error", source = "ErrorMsg" },
  { sev = severity.WARN, name = "Warn", source = "Type" },
  { sev = severity.INFO, name = "Info", source = "Function" },
  { sev = severity.HINT, name = "Hint", source = "Character" },
}

local state = { recording = "" }

local function get_hl(name)
  local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
  return ok and type(hl) == "table" and hl or {}
end

local function fg(name, fallback) return get_hl(name).fg or fallback end

local function set_hl(name, spec) vim.api.nvim_set_hl(0, name, spec) end

local function mode_info()
  local mode = vim.fn.mode(1)
  return modes[mode] or modes[mode:sub(1, 1)] or modes.n
end

local function mode_group(label) return "StatusMode" .. label:gsub("%-", "") end

-- 注释色通常是柔和的灰色；VS Code 等主题把注释做成绿色时，改用前景向背景淡化。
local function muted_color(status, normal, bg)
  local comment = get_hl("Comment").fg
  if comment then
    local r = math.floor(comment / 65536) % 256
    local g = math.floor(comment / 256) % 256
    local b = comment % 256
    local high, low = math.max(r, g, b), math.min(r, g, b)
    if high == 0 or (high - low) / high <= 0.35 then return comment end
  end
  local foreground = status.fg or normal.fg or comment
  if foreground and bg then return rgb.mix(bg, foreground, 0.72) end
  return comment or foreground or 0xffffff
end

local icon_palette =
  { "Azure", "Blue", "Cyan", "Green", "Grey", "Orange", "Purple", "Red", "Yellow" }

-- 每个窗口按自己的缓冲区取图标，分屏里不会沿用当前窗口的图标。
local function file_icon()
  local ok, icons_plugin = pcall(require, "mini.icons")
  if not ok then return "", "StatusFileIcon" end
  local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t")
  local got, icon, hl = pcall(icons_plugin.get, "file", name)
  if not got then return "", "StatusFileIcon" end
  local color = type(hl) == "string" and hl:match "^MiniIcons(%a+)$"
  local group = color and vim.tbl_contains(icon_palette, color) and ("StatusFileIcon" .. color)
    or "StatusFileIcon"
  return icon or "", group
end

-- 只在初始化和切换主题时更新高亮组；日常重绘只查表。
local function update_groups()
  local status = get_hl "StatusLine"
  local normal = get_hl "Normal"
  local bg = status.bg or normal.bg
  local muted = muted_color(status, normal, bg)
  local reverse = status.cterm and status.cterm.reverse
  if not reverse and ((status.fg and not status.ctermfg) or (status.bg and not status.ctermbg)) then
    local spec = vim.deepcopy(status)
    if status.fg and not status.ctermfg then spec.ctermfg = rgb.terminal(status.fg) end
    if status.bg and not status.ctermbg then spec.ctermbg = rgb.terminal(status.bg) end
    set_hl("StatusLine", spec)
  end

  local function base(color, extra)
    local text_color = color or muted
    local spec =
      { fg = text_color, bg = bg, ctermfg = rgb.terminal(text_color), ctermbg = rgb.terminal(bg) }
    if extra then
      for key, value in pairs(extra) do
        spec[key] = value
      end
    end
    return spec
  end

  for _, info in ipairs(mode_groups) do
    local source = get_hl(info.source)
    local bg_color = source.fg or status.fg or muted
    local fg_color = normal.bg or bg or 0x000000
    set_hl(mode_group(info.label), {
      fg = fg_color,
      bg = bg_color,
      ctermfg = normal.ctermbg or rgb.terminal(fg_color),
      ctermbg = source.ctermfg or rgb.terminal(bg_color),
      bold = true,
    })
  end

  set_hl("StatusBranch", base(fg("Conditional", fg("Keyword", muted)), { bold = true }))
  set_hl("StatusMuted", base(muted))
  set_hl("StatusLSP", base(muted))
  set_hl("StatusGitAdd", base(fg("GitSignsAdd", fg("String", muted)), { bold = true }))
  -- Catppuccin 的 GitSignsChange 偏黄，和新增、删除并排时优先用数字色保持橙色。
  set_hl("StatusGitChange", base(fg("Number", fg("GitSignsChange", muted)), { bold = true }))
  set_hl("StatusGitDelete", base(fg("GitSignsDelete", fg("ErrorMsg", muted)), { bold = true }))

  for _, item in ipairs(diagnostic_specs) do
    local group = "Diagnostic" .. item.name
    -- 内置 Catppuccin 没有主题化的 Diagnostic*，沿用诊断模块的语义取色组。
    local color
    if vim.g.colors_name == "catppuccin" then
      color = fg(item.source, fg(group, muted))
    else
      color = fg(group, fg(item.source, muted))
    end
    set_hl("StatusDiag" .. item.name, base(color))
  end

  set_hl("StatusEnv", base(fg("Type", muted), { bold = true }))
  set_hl("StatusScroll", base(fg("Type", muted)))
  set_hl("StatusSearch", base(status.fg or muted))
  set_hl("StatusMacro", base(fg("ErrorMsg", muted), { bold = true }))
  set_hl("StatusFileIcon", base(muted))
  for _, color in ipairs(icon_palette) do
    set_hl("StatusFileIcon" .. color, base(fg("MiniIcons" .. color, muted)))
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
local function search_text()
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
  if last_search and vim.deep_equal(key, last_search.key) then return last_search.text end

  local ok, count = pcall(vim.fn.searchcount, { recompute = true, timeout = 10 })
  local text = ""
  if ok and count.incomplete == 1 then
    text = icons.search .. " ?/??"
  elseif ok and count.total and count.total > 0 then
    local function display(n) return n > count.maxcount and ">" .. count.maxcount or n end
    local total = count.incomplete == 2 and (">" .. count.maxcount) or display(count.total)
    text = ("%s %s/%s"):format(icons.search, display(count.current), total)
  end
  last_search = { key = key, text = text }
  return text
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

local function collect()
  local buf = vim.api.nvim_get_current_buf()
  local mode = mode_info()
  local icon, icon_group = file_icon()
  local heading, is_path = heading_text()
  local branch = vim.b[buf].gitsigns_head
  if type(branch) ~= "string" then branch = "" end

  local diff = vim.b[buf].gitsigns_status_dict
  if type(diff) ~= "table" then diff = {} end
  local git = {}
  local function add_diff(group, icon, count)
    if type(count) == "number" and count > 0 then
      git[#git + 1] = seg(group, icon .. " " .. count)
    end
  end
  add_diff("StatusGitAdd", icons.git_add, diff.added)
  add_diff("StatusGitChange", icons.git_change, diff.changed)
  add_diff("StatusGitDelete", icons.git_delete, diff.removed)

  local counts = vim.diagnostic.count(buf)
  local diag = {}
  for _, item in ipairs(diagnostic_specs) do
    local count = counts[item.sev]
    if count and count > 0 then
      diag[#diag + 1] = seg("StatusDiag" .. item.name, diagnostic_icons[item.sev] .. " " .. count)
    end
  end

  local line = vim.fn.line "."
  local last = math.max(vim.fn.line "$", 1)
  local progress = (line - 1) / math.max(1, last - 1)
  local percent
  if line <= 1 then
    percent = "Top"
  elseif line >= last then
    percent = "Bot"
  else
    percent = string.format("%2d%%", math.floor(progress * 100))
  end
  local bars = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
  local index = math.min(#bars, math.floor(progress * #bars) + 1)

  return {
    mode = mode,
    mode_group = mode_group(mode.label),
    branch = branch,
    heading = heading,
    is_path = is_path,
    icon = icon,
    icon_group = icon_group,
    git = git,
    diag = diag,
    lsp = lsp_names(),
    env = env_name() or "",
    macro = state.recording,
    search = search_text(),
    ruler = string.format("%3d:%d", line, vim.fn.virtcol "."),
    percent = percent,
    scroll = bars[index]:rep(2),
  }
end

function M.render(width)
  if not width then
    if vim.o.laststatus == 3 then
      -- 全局状态栏横跨整屏，不随当前分屏窗口收缩。
      width = vim.o.columns or 120
    else
      local winid = tonumber(vim.g.statusline_winid)
      if not winid or not vim.api.nvim_win_is_valid(winid) then
        winid = vim.api.nvim_get_current_win()
      end
      width = vim.api.nvim_win_get_width(winid)
    end
  end
  if width <= 0 then return "" end
  local data = collect()
  local mode = " " .. data.mode.label .. " "
  local macro = data.macro ~= "" and seg("StatusMacro", icons.macro .. " @" .. data.macro)
  -- 原生录制提示已关。极窄时先保留寄存器，再用剩余列显示模式。
  if macro and width < strwidth(mode) + 2 + macro.width then
    local label = width == 1 and "@" or "@" .. data.macro
    local available = width - strwidth(label)
    local short = truncate(mode, available)
    local prefix = "%#" .. data.mode_group .. "#" .. short
    return prefix .. space(available - strwidth(short)) .. seg("StatusMacro", label).text
  end

  local badge = seg(data.mode_group, truncate(mode, width))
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
  local ruler = keep(seg("StatusMuted", data.ruler))
  local search = keep(seg("StatusSearch", data.search))

  -- 标题和分支先预留短标签的空间，确定可用列数后再截断一次。
  local icon = seg(data.icon_group, data.icon)
  local file_prefix = icon and icon.width + 1 or 0
  local heading_width = math.min(strwidth(data.heading), data.is_path and 36 or math.huge)
  local heading_min = math.min(heading_width, 4)
  local show_heading = reserve(file_prefix + heading_min)
  if not show_heading then icon = keep(icon) end
  local trailing = keep(seg(data.mode_group, " "))
  local percent = keep(seg("StatusMuted", data.percent))
  local scroll = keep(seg("StatusScroll", data.scroll))
  local branch_min = math.min(strwidth(data.branch), 4)
  local show_branch = branch_min > 0 and reserve(strwidth(icons.branch) + 1 + branch_min)
  local diag = keep(join(1, unpack(data.diag)))

  -- 在改动数、语言服务和环境名之前，尽量留出能辨认当前章节的空间。
  if show_heading and data.is_path then
    local extra = math.min(room, math.min(heading_width, 12) - heading_min)
    heading_min = heading_min + extra
    room = room - extra
  end
  local git = keep(join(1, unpack(data.git)))
  local lsp, env
  if data.lsp ~= "" then
    local name = truncate(data.lsp, math.max(8, math.floor(width * 0.25)))
    lsp = keep(seg("StatusLSP", icons.lsp .. " " .. name))
  end
  if data.env ~= "" then
    local name = truncate(data.env, math.max(8, math.min(24, math.floor(width * 0.2))))
    env = keep(seg("StatusEnv", icons.env .. " " .. name))
  end

  local heading, branch
  if show_heading then
    local limit = math.min(heading_width, heading_min + room)
    heading = seg("StatusMuted", truncate(data.heading, limit, data.is_path))
    room = room + heading_min - heading.width
  end
  if show_branch then
    local name = truncate(data.branch, math.min(32, branch_min + room))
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

local function refresh()
  update_groups()
  redraw_status()
end

local function setup()
  -- 关闭命令行里重复的模式提示和宏录制提示。
  vim.opt.showmode = false
  vim.opt.shortmess:append "q"
  vim.o.statusline = "%{%v:lua.require'ui.statusline'.render()%}"

  local group = vim.api.nvim_create_augroup("Statusline", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      update_groups()
      -- 图标颜色由 plugins.icons 在本轮 ColorScheme 回调中更新，随后再刷新一次。
      vim.schedule(refresh)
    end,
  })
  vim.api.nvim_create_autocmd({
    "ModeChanged",
    "BufEnter",
    "BufWinEnter",
    "BufFilePost",
    "FileType",
    "DiagnosticChanged",
    "LspAttach",
    "LspDetach",
  }, { group = group, callback = redraw_status })
  vim.api.nvim_create_autocmd("VimEnter", { group = group, callback = refresh })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "GitSignsUpdate",
    callback = redraw_status,
  })
  vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
    group = group,
    callback = function(event)
      state.recording = event.event == "RecordingEnter" and vim.fn.reg_recording() or ""
      redraw_status()
    end,
  })

  update_groups()
end

setup()

return M
