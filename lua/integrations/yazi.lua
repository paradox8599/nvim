-- :terminal 不解析 Kitty 图片。Yazi 负责生成缩略图，Neovim 把它放在浮窗的预览区。
local api, fn = vim.api, vim.fn
local M = {}
local config = vim.fs.joinpath(fn.stdpath "config", "yazi")
local files = {}
local supported

local function enabled()
  -- 已有独立配置时保留用户的预览器、按键和插件。
  if vim.env.YAZI_CONFIG_HOME or fn.executable "magick" == 0 then return false end
  local home = fn.has "win32" == 1 and vim.env.APPDATA or vim.env.XDG_CONFIG_HOME
  local user_config = vim.fs.joinpath(home or vim.fs.dirname(fn.stdpath "config"), "yazi")
  if fn.isdirectory(user_config) == 1 then return false end
  if supported == nil then
    local ok, result = pcall(vim.ui.img._supported, { timeout = 250 })
    supported = ok and result
  end
  return supported
end

-- 一次只读当前终端自己的临时文件。标记和文件头必须匹配，避免快速换图时显示旧图。
local function read(path, token)
  local ok, data = pcall(fn.readblob, path)
  if not ok then return end
  local id, x, y, w, h, pw, ph, start = data:match "^(%x+) (%d+) (%d+) (%d+) (%d+) (%d+) (%d+)\n()"
  if id ~= token then return end
  local png = data:sub(start)
  if png:sub(1, 8) ~= "\137PNG\r\n\26\n" or #png < 24 then return end
  local pixels = require("plugins.snacks").image.terminal.size()
  local aspect = pixels.cell_width > 0 and pixels.cell_height / pixels.cell_width or 2
  local ratio = tonumber(pw) / tonumber(ph) * aspect
  w, h = tonumber(w), tonumber(h)
  local width, height = math.min(w, h * ratio), math.min(h, w / ratio)
  return {
    id = id,
    png = png,
    x = tonumber(x),
    y = tonumber(y),
    width = math.max(1, math.floor(width + 0.5)),
    height = math.max(1, math.floor(height + 0.5)),
  }
end

-- Yazi 会把 Tab 信息框、重命名等操作画在预览上。此时让出区域，关闭后再恢复。
local function covered(lines, frame)
  for i = frame.y + 2, frame.y + frame.height do
    local text = lines[i]:gsub(" +$", "")
    if api.nvim_strwidth(text) > frame.x then return true end
  end
  return false
end

local function attach(buf, path, key)
  local group = api.nvim_create_augroup("yazi_preview_" .. buf, {})
  local image, frame, queued
  local function hide()
    if image then vim.ui.img.del(image) end
    image = nil
  end

  local function draw()
    queued = false
    if files[key] ~= path then return end
    if api.nvim_get_current_buf() ~= buf then return hide() end
    local win = api.nvim_get_current_win()
    local lines = api.nvim_buf_get_lines(buf, 0, api.nvim_win_get_height(win), false)
    local token = table.concat(lines, "\n"):match "@(%x%x%x%x%x%x%x%x)@ *\n"
    if not frame or frame.id ~= token then
      hide()
      frame = token and read(path, token)
    end
    if not frame then return end
    if
      frame.x + frame.width > api.nvim_win_get_width(win)
      or frame.y + frame.height > #lines
      or covered(lines, frame)
    then
      return hide()
    end
    if image then return end
    local pos = fn.screenpos(win, 1, 1)
    if pos.row == 0 or pos.col == 0 then return end
    image = vim.ui.img.set(frame.png, {
      col = pos.col + frame.x,
      row = pos.row + frame.y,
      width = frame.width,
      height = frame.height,
      zindex = 50,
    })
  end

  local function refresh()
    if queued then return end
    queued = true
    vim.schedule(draw)
  end
  api.nvim_buf_attach(buf, false, { on_lines = refresh })
  api.nvim_create_autocmd("BufLeave", { group = group, buffer = buf, callback = hide })
  api.nvim_create_autocmd("BufEnter", { group = group, buffer = buf, callback = refresh })
  api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      hide()
      frame = nil
      refresh()
    end,
  })
  api.nvim_create_autocmd({ "TermClose", "BufWipeout" }, {
    group = group,
    buffer = buf,
    callback = function()
      hide()
      files[key] = nil
      fn.delete(path)
      api.nvim_del_augroup_by_id(group)
    end,
  })
  refresh()
end

function M.toggle(terminal, dir)
  -- :cd / :lcd 后，Yazi 继承的 $PWD 仍可能指向启动 Neovim 时的目录。
  local cmd = { "yazi", dir or fn.getcwd(0) }
  if not enabled() then return terminal.toggle(cmd) end
  -- Snacks 的终端标识包含 env。重开隐藏浮窗时沿用原路径，按目录和计数隔离。
  local key = terminal.tid(cmd)
  local path = files[key] or fn.tempname()
  local win, created = terminal.get(cmd, {
    env = { YAZI_CONFIG_HOME = config, NVIM_YAZI_PREVIEW = path },
  })
  if not created then return win:toggle() end
  files[key] = path
  attach(win.buf, path, key)
end

return M
