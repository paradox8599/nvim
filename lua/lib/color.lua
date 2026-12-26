-- 界面高亮共用的 RGB 混色与 xterm 256 色映射。
local M = {}

function M.mix(base, tint, amount)
  local result = 0
  for _, unit in ipairs { 65536, 256, 1 } do
    local a = math.floor(base / unit) % 256
    local b = math.floor(tint / unit) % 256
    result = result + math.floor(a + (b - a) * amount + 0.5) * unit
  end
  return result
end

-- 把 RGB 映射到最接近的 xterm 256 色，供未开启真彩色的终端回退。
local terminal_cache = {}
function M.terminal(rgb)
  if not rgb then return nil end
  if terminal_cache[rgb] then return terminal_cache[rgb] end
  local r, g, b = math.floor(rgb / 65536) % 256, math.floor(rgb / 256) % 256, rgb % 256
  local best, distance = 16, math.huge
  local steps = { 0, 95, 135, 175, 215, 255 }
  for ri = 1, 6 do
    for gi = 1, 6 do
      for bi = 1, 6 do
        local dr, dg, db = r - steps[ri], g - steps[gi], b - steps[bi]
        local d = dr * dr + dg * dg + db * db
        if d < distance then
          distance = d
          best = 16 + 36 * (ri - 1) + 6 * (gi - 1) + (bi - 1)
        end
      end
    end
  end
  for i = 0, 23 do
    local level = 8 + 10 * i
    local dr, dg, db = r - level, g - level, b - level
    local d = dr * dr + dg * dg + db * db
    if d < distance then
      distance = d
      best = 232 + i
    end
  end
  terminal_cache[rgb] = best
  return best
end

-- 同时设置真彩色和 256 色终端的前景、背景。
function M.set(name, fg, bg, bold)
  vim.api.nvim_set_hl(0, name, {
    fg = fg,
    bg = bg,
    bold = bold,
    ctermfg = M.terminal(fg),
    ctermbg = M.terminal(bg),
  })
end

return M
