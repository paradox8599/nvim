-- 文件类型属于缓冲区，折叠和折行则由每个窗口分别记住。
local M = {}
local api = vim.api
local group = api.nvim_create_augroup("MarkdownWindows", {})

local function summary()
  local first, last = vim.v.foldstart, vim.v.foldend
  return ("%s   ··· %d lines"):format(vim.fn.getline(first), last - first + 1)
end

-- 大文件没有折叠函数可供识别。只撤销本模块设置的缩进，不动其他类型的同名选项。
local owner
local function indent_owner()
  return api.nvim_get_option_info2("breakindentopt", { scope = "local" }).last_set_sid
end

local function current(win)
  if win.foldtext == summary then return true end
  if owner and indent_owner() == owner and vim.opt_local.breakindentopt:get().list == "-1" then
    return false
  end
end

local function sync()
  local win, fold = vim.wo[0][0], vim.b.markdown_fold
  local old = current(win)
  if old == fold then return end
  if old then vim.cmd "setlocal foldmethod< foldexpr< foldlevel< foldtext< fillchars<" end
  if fold == nil then
    vim.cmd "setlocal linebreak< breakindentopt<"
    return
  end

  -- 中英混排时不在空格处提前折行，列表续行与正文对齐。
  win.linebreak = false
  vim.opt_local.breakindentopt:append "list:-1"
  if not fold then
    owner = owner or indent_owner()
    return
  end
  win.foldlevel = 99
  win.foldexpr = vim.treesitter.foldexpr
  win.foldmethod = "expr"
  win.foldtext = summary
  vim.opt_local.fillchars:append "fold: "
end

-- 可见分屏立即更新；隐藏或继承旧选项的窗口在 BufWinEnter 时校正。
local function update(fold)
  vim.b.markdown_fold = fold
  sync()
  for _, win in ipairs(vim.fn.win_findbuf(api.nvim_get_current_buf())) do
    if win ~= api.nvim_get_current_win() then api.nvim_win_call(win, sync) end
  end
end

function M.setup(fold)
  api.nvim_clear_autocmds { group = group, buf = 0 }
  api.nvim_create_autocmd("BufWinEnter", { group = group, buf = 0, callback = sync })
  update(fold or false)
  vim.b.undo_ftplugin = (vim.b.undo_ftplugin or "")
    .. "\ncall v:lua.require'languages.markdown_windows'.reset()"
end

function M.reset() update(nil) end

return M
