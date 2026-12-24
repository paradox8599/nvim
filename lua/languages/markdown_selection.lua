-- Markdown 可视选区操作。保持原生 K 和 Surround 的 S，所有标记用一次编辑完成。
local api = vim.api

-- 只读取系统剪贴板中的单个网页地址。括号用尖括号包住，避免提前结束链接。
local function clipboard_url()
  local url = vim.trim(vim.fn.getreg "+")
  if not url:lower():match "^https?://[^/%s]+" or url:find '[%s%c<>"]' then
    vim.notify("Copy an HTTP or HTTPS URL first", vim.log.levels.WARN)
    return
  end
  if url:find "[()]" then url = "<" .. url .. ">" end

  return url
end

-- 文本本身有反引号时，使用更长的定界符，避免提前结束代码。
local function wrap(text, style, href)
  local left, body, right = text:match "^(%s*)(.-)(%s*)$"
  if body == "" then return text end
  if href then
    return left .. "[" .. body:gsub("([%[%]])", "\\%1") .. "](" .. href .. ")" .. right
  end
  if style == "`" then
    for run in body:gmatch "`+" do
      if #run >= #style then style = run .. "`" end
    end
    if body:match "^`" or body:match "`$" then body = " " .. body .. " " end
  end
  return left .. style .. body .. style .. right
end

-- 字节列由 Neovim 计算，兼容中文、反向和整行选区。多行按行包裹，跳过空行。
return function(style)
  local mode = vim.fn.mode()
  local rows = vim.fn.getregionpos(vim.fn.getpos "v", vim.fn.getpos ".", {
    type = mode,
    exclusive = vim.o.selection == "exclusive",
  })
  local href
  if style == "link" then
    if #rows ~= 1 or mode == vim.keycode "<C-v>" then
      return vim.notify("Select text on a single line", vim.log.levels.WARN)
    end
    href = clipboard_url()
    if not href then return end
  end
  local start = rows[1][1][2] - 1
  local lines = api.nvim_buf_get_lines(0, start, start + #rows, false)
  for i, positions in ipairs(rows) do
    local first, last = positions[1][3], positions[2][3]
    local line = lines[i]
    -- 空行或块选区超出行尾时，getregionpos 返回第 0 列。
    if first > 0 then
      lines[i] = line:sub(1, first - 1)
        .. wrap(line:sub(first, last), style, href)
        .. line:sub(last + 1)
    end
  end
  vim.cmd.normal { args = { vim.keycode "<Esc>" }, bang = true }
  api.nvim_buf_set_lines(0, start, start + #lines, false, lines)
  api.nvim_win_set_cursor(0, { start + 1, math.max(0, rows[1][1][3] - 1) })
end
