-- 根据实际说明转换显示文字，同一个键在正文、侧栏和搜索窗口可以有不同用途。
local labels = {
  -- 原生帮助索引和 Lua 函数名。
  [":help &-default"] = "Repeat substitution with flags",
  [":help Y-default"] = "Yank to end of line",
  [":help v_star-default"] = "Search forward for selection",
  [":help v_#-default"] = "Search backward for selection",
  [":help v_@-default"] = "Replay macro on selected lines",
  [":help i_CTRL-W-default"] = "Delete previous word",
  [":help i_CTRL-U-default"] = "Delete text before cursor",
  ["vim.lsp.buf.hover()"] = "Show documentation",
  ["vim.lsp.buf.signature_help()"] = "Show function signature",
  ["vim.lsp.buf.document_symbol()"] = "List document symbols",
  ["vim.lsp.buf.code_action()"] = "Show code actions",
  ["vim.lsp.buf.rename()"] = "Rename symbol",
  ["vim.lsp.codelens.run()"] = "Run CodeLens action",
  ["vim.lsp.buf.references()"] = "Find references",
  ["vim.lsp.buf.implementation()"] = "Go to implementation",
  ["vim.lsp.buf.type_definition()"] = "Go to type definition",
  ["vim.snippet.jump if active, otherwise <Tab>"] = "Next snippet field or Tab",
  ["vim.snippet.jump if active, otherwise <S-Tab>"] = "Previous snippet field or Shift-Tab",
  ["Comment textobject"] = "Comment block",

  -- Quickfix 和位置列表有按文件跳转的命令；标签还可以在预览窗口里切换。
  [":cnfile"] = "Next quickfix file",
  [":cpfile"] = "Previous quickfix file",
  [":lnfile"] = "Next location list file",
  [":lpfile"] = "Previous location list file",
  [":ptnext"] = "Preview next tag match",
  [":ptprevious"] = "Preview previous tag match",

  -- 修正容易误解的原生移动说明，其余沿用 which-key。
  ["Next ftFT"] = "Repeat character search",
  ["Prev ftFT"] = "Reverse character search",
  ["Prev empty line"] = "Previous paragraph",
  ["Next empty line"] = "Next paragraph",
  ["Move before prev char"] = "Stop after previous character match",
  ["Start of line (non ws)"] = "First nonblank character",
  ["Move to prev char"] = "Find character backward",
  ["Move to next char"] = "Find character forward",
  ["Top this line"] = "Scroll line to top",
  ["Bottom this line"] = "Scroll line to bottom",
  ["Left this line"] = "Scroll cursor to left edge",
  ["Right this line"] = "Scroll cursor to right edge",
  ["Go to the up window"] = "Focus window above",
  ["Go to the down window"] = "Focus window below",
  ["Split window"] = "Split horizontally",
  ["Equally high and wide"] = "Equalize window sizes",

  -- 补充仅靠拆分单词不易看懂的插件命令。
  prev_source = "Previous sidebar view",
  next_source = "Next sidebar view",
  git_add_file = "Stage file",
  git_add_all = "Stage all changes",
  git_toggle_file_stage = "Stage or unstage file",
  git_revert_file = "Restore file from HEAD",
  git_undo_last_commit = "Undo commit and keep changes staged",
  qflist = "Send results to quickfix",
  ["pick_win, jump"] = "Choose window and open result",
  ["Change a surrounding pair, putting replacements on new lines"] = "Change pair and insert line breaks",
}

-- 五类列表使用相同的前后、首尾命名，保留不属于这些列表的其他命令。
for prefix, name in pairs {
  [""] = "argument file",
  b = "buffer",
  c = "quickfix item",
  l = "location list item",
  t = "tag match",
} do
  labels[":" .. prefix .. "next"] = "Next " .. name
  labels[":" .. prefix .. "previous"] = "Previous " .. name
  labels[":" .. prefix .. "rewind"] = "First " .. name
  labels[":" .. prefix .. "last"] = "Last " .. name
end

-- 用文字解释文本对象预设里的符号，例如 inner [(]) 和 [(]) block。
for symbol, name in pairs {
  ["[(]) block"] = "parentheses",
  ["[{]} block"] = "braces",
  ["[] block"] = "brackets",
  ["<> block"] = "angle brackets",
  ['" string'] = "double quotes",
  ["' string"] = "single quotes",
  ["` string"] = "backticks",
} do
  labels["inner " .. symbol:gsub(" block$", "")] = "Inside " .. name
  labels[symbol] = "Around " .. name
end

-- Ultimate Autopair 会为同一按键列出多条规则，按首条规则归纳成一行。
local pairs_labels = {
  ["backspace key map"] = "Delete paired delimiters",
  ["newline key map"] = "Dismiss completion or split pair on newline",
  ["space key map"] = "Insert balanced spaces inside pair",
  ["fastwarp key map"] = "Move closing delimiter forward",
  ["reverse fastwarp key map"] = "Move closing delimiter backward",
  ["close key map"] = "Close open pairs",
}

-- 按原始说明处理，避免用固定键名覆盖文件树等窗口的局部映射。
return function(desc)
  if labels[desc] then return labels[desc] end
  local rule = desc:match "^autopairs ([^\n]+)"
  if rule then
    if pairs_labels[rule] then return pairs_labels[rule] end
    if rule:find "ambiguous" then return "Pair or skip quotes" end
    if rule:find "<!%-%-" then return "Pair HTML comment delimiters" end
    if rule:find "start pair" then return "Insert paired delimiters" end
    if rule:find "end pair" then return "Insert or skip closing delimiter" end
  end
  if desc:find "^Opens filepath or URI" then return "Open link or file externally" end
  local direction = desc:match "^Jump to the (%a+) diagnostic in the current buffer$"
  if direction then return direction:gsub("^.", string.upper) .. " diagnostic" end
  if desc:find "^Add a surrounding pair around " then
    return (desc:gsub("^Add a surrounding pair around ", "Surround "):gsub(" %(%a+ mode%)$", ""))
  end
  if desc:find "^[a-z][a-z_]+$" then
    desc = desc:gsub("^order_by_", "sort_by_"):gsub("_", " "):gsub("git ", "Git ")
    return (desc:gsub("^.", string.upper))
  end
  return (
    desc
      :gsub("^Prev ", "Previous ")
      :gsub("^inner ", "Inside ")
      :gsub(" with ws$", " with whitespace")
  )
end
