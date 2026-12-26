-- nvim -u NONE -i NONE -n --headless -l tests/rename.lua
package.path = "./lua/?.lua;" .. package.path
local api, uv, fn = vim.api, vim.uv, vim.fn
local rename = require "languages.file_rename"
local move = require "languages.rename_noreplace"
local dir = fn.tempname()
assert(fn.mkdir(dir) == 1)
vim.o.undodir, vim.o.backupdir = ".", "."

local function write(path, text) assert(fn.writefile({ text }, path, "b") == 0) end
local function read(path) return table.concat(fn.readfile(path, "b"), "\n") end
local function replace(path)
  write(path .. ".tmp", "replaced")
  assert(uv.fs_rename(path .. ".tmp", path))
end

local function run()
  local message, level
  vim.notify = function(msg, severity)
    message, level = msg, severity
  end
  local function attempt(name, target, race)
    local path = vim.fs.joinpath(dir, name)
    write(path, "original")
    vim.cmd("edit " .. fn.fnameescape(path))
    local from = api.nvim_buf_get_name(0)
    local to = from:sub(1, #from - #name) .. target
    vim.ui.input = function(_, done) done(target) end
    -- 在最后一次路径检查与系统调用之间插入外部写入。
    package.loaded["languages.rename_noreplace"] = function(src, dst)
      if race then race(src, dst) end
      return move(src, dst)
    end
    message, level = nil, nil
    rename.current()
    if target:match "%.blocked$" or race then
      assert(level == vim.log.levels.ERROR, message)
    else
      assert(api.nvim_buf_get_name(0) == to and not uv.fs_lstat(from), message)
    end
    return from, to
  end

  -- 不补末尾换行，改名后仍能正常写入。
  local _, saved = attempt("a.txt", "新 名字.txt")
  assert(read(saved) == "original" and not vim.bo.modified)
  api.nvim_set_current_line "edited"
  vim.cmd "silent write"
  assert(fn.readfile(saved)[1] == "edited")

  local old, new = attempt("b", "b.txt", function(_, dst) write(dst, "external") end)
  assert(read(old) == "original" and read(new) == "external")

  old, new = attempt("c", "c.txt", replace)
  assert(not uv.fs_lstat(old) and read(new) == "replaced")

  -- 触发缓冲区改名失败；仅当旧路径仍空闲时才可回滚。
  api.nvim_create_autocmd("BufWriteCmd", { pattern = "*.blocked", callback = function() end })
  old, new = attempt("d", "d.blocked")
  assert(read(old) == "original" and not uv.fs_lstat(new))
  assert(api.nvim_buf_get_name(0) == old)
  old, new = attempt("e", "e.blocked", function(src, dst)
    if src:match "%.blocked$" then write(dst, "external") end
  end)
  assert(read(old) == "external" and read(new) == "original")

  -- :file 期间目标被替换：保留新文件，后续普通保存仍需确认。
  old, new = attempt("f", "f.txt", function(_, dst)
    api.nvim_create_autocmd("BufFilePost", { once = true, callback = function() replace(dst) end })
  end)
  assert(not uv.fs_lstat(old) and read(new) == "replaced")
  api.nvim_set_current_line "edited"
  assert(not pcall(vim.cmd.write) and read(new) == "replaced")
end

local ok, err = xpcall(run, debug.traceback)
assert(fn.delete(dir, "rf") == 0)
assert(ok, err)
print "rename: OK"
