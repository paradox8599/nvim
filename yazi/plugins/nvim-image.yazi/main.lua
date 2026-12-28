-- 在 Yazi 的异步预览任务中转换。移动光标时，Yazi 会取消尚未完成的任务。
local M = {}

function M:peek(job)
  local path = os.getenv "NVIM_YAZI_PREVIEW"
  local area = job.area
  if not path or area.w < 10 then return require("image"):peek(job) end

  ya.sleep(rt.preview.image_delay / 1000)
  local cmd = require("magick").with_limit()
  -- 只取首帧，限制经终端传输的数据量。沿用 Yazi 的 ImageMagick 资源限制。
  cmd:arg { "-define", "filename:literal=true", "-define", "image:frames=0", tostring(job.file.path) }
  cmd:arg { "-auto-orient", "-strip", "-thumbnail", "640x640>", "png32:-" }
  local output = cmd:output()
  if not output or not output.status.success or #output.stdout < 24 then
    return require("image"):peek(job)
  end

  -- 标记随预览区一起重绘、消失。路径和二进制数据不经过终端。
  local id = ya.hash(tostring(ya.time()) .. tostring(job.file.path)):sub(1, 8)
  local w, h = string.unpack(">I4I4", output.stdout, 17)
  local header = string.format("%s %d %d %d %d %d %d\n", id, area.x, area.y, area.w, area.h, w, h)
  if not fs.write(Url(path), header .. output.stdout) then return require("image"):peek(job) end
  local marker = ui.Line("@" .. id .. "@"):style(ui.Style():hidden())
  ya.preview_widget(job, ui.Text(marker):area(area))
end

function M:seek() end

return M
