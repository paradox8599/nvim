-- Markdown 截图粘贴。仅按下 Space mp 时读取剪贴板，不接管普通粘贴或下载 URL。
local api, uv = vim.api, vim.uv
local feedback = require "ui.feedback"

-- 各平台都向标准输出写 PNG 字节。项目路径只交给 Neovim，不拼入命令。
local function reader()
  if vim.fn.has "mac" == 1 then
    -- macOS 使用自带的 AppKit，兼容只有 TIFF 数据的截图。
    return {
      "osascript",
      "-l",
      "JavaScript",
      "-e",
      [[
ObjC.import("AppKit")
const board = $.NSPasteboard.generalPasteboard
let data = board.dataForType($.NSPasteboardTypePNG)
if (!data.length) {
  const tiff = board.dataForType($.NSPasteboardTypeTIFF)
  if (tiff.length) {
    data = $.NSBitmapImageRep.imageRepWithData(tiff).representationUsingTypeProperties($.NSBitmapImageFileTypePNG, $({}))
  }
}
if (data.length) $.NSFileHandle.fileHandleWithStandardOutput.writeData(data)
]],
    }
  end
  if vim.fn.has "win32" == 1 or vim.fn.has "wsl" == 1 then
    -- WSL 从宿主机剪贴板读取，图片仍由当前 Neovim 写入文档目录。
    return {
      "powershell.exe",
      "-NoProfile",
      "-NonInteractive",
      "-STA",
      "-Command",
      [[
Add-Type -AssemblyName System.Windows.Forms
$image = [System.Windows.Forms.Clipboard]::GetImage()
if ($image) {
  $stream = New-Object System.IO.MemoryStream
  $image.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
  $stream.WriteTo([Console]::OpenStandardOutput())
}
]],
    }
  end
  if vim.env.WAYLAND_DISPLAY then return { "wl-paste", "--no-newline", "--type", "image/png" } end
  return { "xclip", "-selection", "clipboard", "-out", "-target", "image/png" }
end

-- 允许通过目录别名打开文档，但不通过 assets 链接把剪贴板内容写到其他地方。
local function asset_dir(path)
  local parent = assert(uv.fs_realpath(vim.fs.dirname(path)))
  local dir = vim.fs.joinpath(parent, "assets")
  local stat, err, code = uv.fs_lstat(dir)
  if code == "ENOENT" then
    local ok, reason, status = uv.fs_mkdir(dir, 493)
    if not ok and status ~= "EEXIST" then error(reason, 0) end
    stat, err = uv.fs_lstat(dir)
  end
  if not stat then error(err, 0) end
  if stat.type ~= "directory" then
    error("Expected a regular assets directory, not a link or file: " .. dir, 0)
  end
  return dir
end

-- 同一秒内多次粘贴时追加序号。独占创建文件，即使两个进程同时写入也不会覆盖旧图。
local function save(dir, data)
  local stem = os.date "screenshot-%Y%m%d-%H%M%S"
  local index = 1
  while true do
    local name = stem .. (index == 1 and "" or "-" .. index) .. ".png"
    local path = vim.fs.joinpath(dir, name)
    local fd, err, code = uv.fs_open(path, "wx", 420)
    if fd then
      local size, reason = uv.fs_write(fd, data, 0)
      local closed, failure = uv.fs_close(fd)
      if size == #data and closed then return name end
      uv.fs_unlink(path)
      error(reason or failure or "Incomplete PNG write")
    end
    if code ~= "EEXIST" then error(err) end
    index = index + 1
  end
end

-- 空行直接插入，正文下方另起一行，沿用当前缩进。链接使用跨平台的相对路径。
local function insert(path, row, data)
  local line = api.nvim_get_current_line()
  local indent = line:match "^%s*"
  local name = save(asset_dir(path), data)
  local text = indent .. "![Screenshot](assets/" .. name .. ")"
  local start = line == indent and row - 1 or row
  api.nvim_buf_set_lines(0, start, row, false, { text })
  api.nvim_win_set_cursor(0, { start + 1, #indent })
  return name
end

return function()
  local buf = api.nvim_get_current_buf()
  local path = api.nvim_buf_get_name(buf)
  if path == "" or path:find "://" or vim.bo.buftype ~= "" then
    return vim.notify "Save the Markdown file locally first"
  end
  if not vim.bo.modifiable or vim.bo.readonly then return vim.notify "Buffer is read-only" end
  local cmd = reader()
  if vim.fn.executable(cmd[1]) == 0 then
    return vim.notify("Image paste requires " .. cmd[1], vim.log.levels.WARN)
  end

  -- 剪贴板读取可能较慢。等待期间若已换行、切换文档或修改内容，则取消写入。
  local row = vim.fn.line "."
  local tick = api.nvim_buf_get_changedtick(buf)
  local task = feedback.start "Reading clipboard image"
  local function finish(out)
    -- 区分工具执行出错与空剪贴板。完整错误可在 Space fn 回看。
    if out.code == 124 then
      return feedback.finish(task, "Image paste timed out", "Clipboard read exceeded 5 seconds")
    end
    if out.code ~= 0 then
      local detail = vim.trim(out.stderr or "")
      if detail == "" then detail = cmd[1] .. " exited with code " .. out.code end
      return feedback.finish(task, "Could not read clipboard image", detail)
    end
    if not vim.startswith(out.stdout or "", "\137PNG\r\n\26\n") then
      feedback.dismiss(task)
      return vim.notify("No PNG image on the clipboard", vim.log.levels.WARN)
    end
    if
      api.nvim_get_current_buf() ~= buf
      or api.nvim_buf_get_name(buf) ~= path
      or api.nvim_buf_get_changedtick(buf) ~= tick
      or vim.fn.line "." ~= row
      or vim.bo.filetype ~= "markdown"
      or not vim.bo.modifiable
      or vim.bo.readonly
    then
      feedback.dismiss(task)
      return vim.notify "Image paste cancelled: buffer or cursor changed"
    end
    local ok, name = pcall(insert, path, row, out.stdout)
    if ok then
      feedback.finish(task, "Saved assets/" .. name)
    else
      feedback.finish(task, "Image paste failed", tostring(name))
    end
  end
  local ok, err = pcall(vim.system, cmd, { timeout = 5000 }, vim.schedule_wrap(finish))
  if not ok then feedback.finish(task, "Image paste failed", tostring(err)) end
end
