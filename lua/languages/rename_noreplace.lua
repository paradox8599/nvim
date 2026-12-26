-- 原子改名。普通 rename 会覆盖目标，先 link 再 unlink 可能误删刚替换的源文件。
-- 运行时、系统或文件系统缺少支持时，保留现场并返回错误。
local function load()
  local ffi = require "ffi"
  if ffi.os == "Windows" then
    ffi.cdef [[
      int __stdcall MoveFileExW(const void *, const void *, unsigned long);
      unsigned long __stdcall GetLastError(void);
    ]]
    local move, last_error = ffi.C.MoveFileExW, ffi.C.GetLastError
    local function wide(path) return vim.uv.wtf8_to_utf16(path) .. "\0\0" end
    return function(from, to)
      -- flags = 0：禁止覆盖，也禁止跨卷复制后删除。
      if move(wide(from), wide(to), 0) ~= 0 then return true end
      return nil, "MoveFileExW: Windows error " .. tonumber(last_error())
    end
  end

  local move
  if ffi.os == "OSX" then
    ffi.cdef "int renamex_np(const char *, const char *, unsigned int);"
    local rename = ffi.C.renamex_np
    move = function(from, to) return rename(from, to, 4) end -- RENAME_EXCL
  elseif ffi.os == "Linux" then
    ffi.cdef "int renameat2(int, const char *, int, const char *, unsigned int);"
    local rename = ffi.C.renameat2
    move = function(from, to) return rename(-100, from, -100, to, 1) end -- AT_FDCWD, RENAME_NOREPLACE
  else
    error(ffi.os)
  end
  ffi.cdef "char *strerror(int);"
  return function(from, to)
    if move(from, to) == 0 then return true end
    local errno = ffi.errno()
    return nil, ffi.string(ffi.C.strerror(errno))
  end
end

local available, move = pcall(load)
return function(from, to)
  if not available then return nil, "Atomic rename unavailable: " .. tostring(move) end
  local ok, moved, err = pcall(move, from, to)
  if not ok then return nil, tostring(moved) end
  return moved, err
end
