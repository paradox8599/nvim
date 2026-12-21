-- 用 Neovim 原生高亮标出 Git 冲突，只在读到冲突标记的文件中监听编辑。

local api = vim.api
local ns = api.nvim_create_namespace "git_conflicts"

-- 标记从行首开始，由至少七个相同符号组成。只取符号，忽略后面的分支名。
local marker = [[^\([<>=|]\)\1\{6,}\ze\%(\s\|$\)]]

-- 覆盖整行背景，保留语法颜色。行号从零开始，结束行不包含在内。
local function highlight(buf, first, last, group)
  api.nvim_buf_set_extmark(buf, ns, first, 0, {
    end_row = last,
    hl_group = group,
    hl_eol = true,
  })
end

-- 只给成对的完整冲突着色，避免手动删除标记时把后续正文也染色。
local function refresh(event)
  local buf = event.buf
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local first, base, split, width
  for _, match in ipairs(vim.fn.matchbufline(buf, marker, 1, "$")) do
    local kind, row = match.text:sub(1, 1), match.lnum - 1
    if kind == "<" then
      first, base, split, width = row, nil, nil, #match.text
    elseif first and #match.text == width then
      if kind == "|" and not split then
        base = row
      elseif kind == "=" then
        split = row
      elseif kind == ">" then
        if split then
          -- 当前版本用蓝色，传入版本用绿色。diff3 的共同祖先单独用浅底色。
          highlight(buf, first, base or split, "DiffText")
          if base then highlight(buf, base, split, "DiffChange") end
          highlight(buf, split + 1, row + 1, "DiffAdd")
        end
        first = nil
      end
    end
  end
end

-- 普通文件只检查起始标记。冲突文件在普通模式编辑后和退出插入模式时刷新。
api.nvim_create_autocmd("BufReadPost", {
  callback = function(event)
    local buf = event.buf
    if vim.bo[buf].buftype ~= "" then return end
    if not vim.b[buf].watching_conflicts then
      if not vim.fn.matchbufline(buf, "^<<<<<<<", 1, "$")[1] then return end
      api.nvim_create_autocmd(
        { "TextChanged", "InsertLeave" },
        { buffer = buf, callback = refresh }
      )
      vim.b[buf].watching_conflicts = true
    end
    refresh(event)
  end,
})
