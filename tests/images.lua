-- nvim -u NONE -i NONE -n --headless -l tests/images.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd())
local api, uv, fn = vim.api, vim.uv, vim.fn
local assets = require "languages.markdown_assets"
local root = fn.tempname()
assert(fn.mkdir(root) == 1)
uv.os_tmpdir = function() return root end
vim.o.undodir, vim.o.backupdir = ".", "."

local function write(path, text) assert(fn.writefile({ text }, path, "b") == 0) end
local function read(path) return table.concat(fn.readfile(path, "b"), "\n") end

local function run()
  local message, buttons
  vim.notify = function(msg) message = msg end
  vim.ui.input = function(_, done) done "new" end
  local dir, doc, old, new
  local plain = "![](assets/old.png)"
  local function open(name, text)
    dir = root .. "/" .. name
    assert(fn.mkdir(dir .. "/assets", "p") == 1)
    doc, old, new = dir .. "/a.md", dir .. "/assets/old.png", dir .. "/assets/new.png"
    write(old, "image")
    write(doc, text or plain)
    vim.cmd.edit(fn.fnameescape(doc))
    vim.bo.filetype = "markdown"
    vim.treesitter.start(0, "markdown")
    api.nvim_win_set_cursor(0, { 1, 6 })
  end
  local function rename(during_confirm)
    message, buttons = nil, nil
    fn.confirm = function(_, choices)
      buttons = choices
      if during_confirm then during_confirm() end
      return 1
    end
    assets.rename()
    assert(vim.wait(3000, function() return message ~= nil end), "rename timed out")
  end

  open("hardlink", plain .. " ![](assets/other.png)")
  assert(uv.fs_link(old, dir .. "/assets/other.png"))
  rename()
  assert(message:find "hard%-linked" and not buttons and not uv.fs_stat(new), message)
  assert(read(doc) == plain .. " ![](assets/other.png)")

  open "conflict"
  vim.b.disk_conflict = true
  rename()
  assert(not buttons and not uv.fs_stat(new) and read(doc) == plain, message)

  open("query", '![](<assets%2Fold.png?a=1&amp;b=2#x> "title")')
  rename()
  assert(not uv.fs_stat(old) and read(new) == "image", message)
  assert(read(doc) == '![](<assets/new.png?a=1&amp;b=2#x> "title")')

  for i, entity in ipairs { "&#46;", "&#x2e;", "&period;" } do
    open("entity" .. i)
    local ref = "![](assets/old" .. entity .. "png)"
    write(dir .. "/b.md", ref)
    rename()
    assert(buttons and not buttons:find "remove" and read(old) == read(new), message)
    assert(read(doc) == "![](assets/new.png)" and read(dir .. "/b.md") == ref)
  end

  -- 只改末尾换行，规范化后的文本不变。
  open "confirmation"
  rename(function() assert(fn.writefile({ plain }, doc) == 0) end)
  assert(read(doc) == plain .. "\n" and not uv.fs_stat(new), message)

  -- 已完成备份并修改缓冲区，实际保存前又有外部写入。
  open "backup"
  api.nvim_buf_attach(0, false, {
    on_lines = function()
      write(doc, "external")
      return true
    end,
  })
  rename()
  assert(read(doc) == "external" and read(old) == "image", message)
  assert(read(assert(message:match " <%- ([^\n]+)")) == plain)
end

local ok, err = xpcall(run, debug.traceback)
assert(fn.delete(root, "rf") == 0)
assert(ok, err)
print "images: OK"
