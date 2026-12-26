-- 只在操作完成后短暂标出结果，保留语法前景色和原生按键行为。
local api = vim.api
local color = require "lib.color"
local c = require "ui.colors"
local feedback = require "ui.feedback"

local function colors()
  color.set("OpYank", nil, color.mix(c.base, c.blue, 0.32))
  color.set("OpPut", nil, color.mix(c.base, c.green, 0.28))
  color.set("OpUndo", nil, color.mix(c.base, c.mauve, 0.32))
  color.set("OpEdit", nil, color.mix(c.base, c.yellow, 0.26))
  color.set("OpSearch", c.yellow, c.surface0)
end
colors()
api.nvim_create_autocmd("ColorScheme", { callback = colors })

-- 原生高亮负责行、字符和矩形选区，自动跳过删除、修改和宏回放。
api.nvim_create_autocmd("TextYankPost", {
  callback = function()
    if not feedback.replaying then vim.hl.hl_op { higroup = "OpYank", timeout = 150 } end
  end,
})
api.nvim_create_autocmd("TextPutPost", {
  callback = function()
    if not feedback.replaying and vim.v.event.regname ~= "_" then
      vim.hl.hl_op { higroup = "OpPut", timeout = 200 }
    end
  end,
})

local ns = api.nvim_create_namespace "operations"
local active
local function clear()
  if active and api.nvim_buf_is_loaded(active.buf) then
    api.nvim_buf_clear_namespace(active.buf, ns, 0, -1)
  end
  active = nil
end

local function flash(buf, ms)
  clear()
  local current = { buf = buf }
  active = current
  api.nvim__ns_set(ns, { wins = { api.nvim_get_current_win() } })
  vim.defer_fn(function()
    if active == current then clear() end
  end, ms)
end
api.nvim_create_autocmd(
  { "WinLeave", "BufLeave", "InsertEnter", "CmdlineEnter" },
  { callback = clear }
)

-- 在命中行末显示序号，不挤动正文。和状态栏共用一次有超时限制的计数。
local function search(buf, d)
  if not (d.cmd or ""):match "^[nN*#]$" or not (d.moved or vim.o.wrapscan) then return end
  local count, exact = require("ui.statusline").search_count()
  if not exact or count == "" then return end
  flash(buf, 900)
  active.search = true
  local row = api.nvim_win_get_cursor(0)[1] - 1
  api.nvim_buf_set_extmark(buf, ns, row, 0, { virt_text = { { " " .. count .. " ", "OpSearch" } } })
end

-- 撤销的 '[ 和 '] 可能包含相邻行，Dial 也可能留着旧标记。只记录同一轮修改的
-- 字节坐标，不读取正文。连续的大小写转换合为一段，批量操作限制标记数量。
local attached, batch = {}, nil
local function changed(_, buf, _, row, col, _, old_rows, old_cols, _, rows, cols)
  if not batch or batch.buf ~= buf or batch.done then
    local current = { buf = buf, spans = {} }
    batch = current
    vim.schedule(function() current.done = true end)
  end
  local spans = batch.spans
  local last = spans[#spans]
  local finish = rows == 0 and col + cols or cols
  if last and row == last[3] and col == last[4] then
    last[3], last[4] = row + rows, finish
    return
  end
  -- 撤销时按相反顺序修改；如果之前的坐标会偏移，只保留能准确定位的部分。
  if last and row <= last[3] then
    local same_line = row == last[1] and row == last[3] and old_rows == 0 and rows == 0
    if same_line and col + old_cols == last[2] then
      last[2], last[4] = col, last[4] + cols - old_cols
      return
    end
    if rows ~= old_rows or row == last[3] and col < last[4] and cols ~= old_cols then
      batch.spans = {}
      spans = batch.spans
    end
  end
  if #spans < 64 then spans[#spans + 1] = { row, col, row + rows, finish } end
end

api.nvim_create_autocmd("BufEnter", {
  callback = function(e)
    if attached[e.buf] or vim.bo[e.buf].buftype ~= "" then return end
    attached[e.buf] = api.nvim_buf_attach(e.buf, false, {
      on_bytes = changed,
      on_detach = function(_, buf) attached[buf] = nil end,
    })
  end,
})

local edit = { "~", "gu", "gU", "g~", "<C-A>", "<C-X>", "g<C-A>", "g<C-X>" }
api.nvim_create_autocmd("CmdAtom", {
  callback = function(e)
    local d = e.data
    if active and active.search then clear() end
    if e.buf ~= api.nvim_get_current_buf() then return end
    if e.match == "motion" then return search(e.buf, d) end
    if not d.changed or not batch or batch.buf ~= e.buf then return end
    local spans = batch.spans
    batch = nil
    local undo = d.cmd == "u" or d.cmd == "<C-R>"
    local key = e.match == "mapping" and vim.fn.keytrans(d.lhs or "") or d.operator or d.cmd
    -- 重复粘贴已经触发 TextPutPost。
    if d.cmd == "p" or d.cmd == "P" then return end
    local repeat_edit = (d.lhs or ""):match "^%d*%.$"
    if not undo and not repeat_edit and not vim.tbl_contains(edit, key) then return end

    flash(e.buf, undo and 250 or 150)
    local group = undo and "OpUndo" or "OpEdit"
    local marked = false
    for _, s in ipairs(spans) do
      if s[1] ~= s[3] or s[2] ~= s[4] then
        api.nvim_buf_set_extmark(e.buf, ns, s[1], s[2], {
          end_row = s[3],
          end_col = s[4],
          hl_group = group,
          priority = vim.hl.priorities.user,
          strict = false,
          undo_restore = false,
        })
        marked = true
      end
    end
    -- 纯删除后没有可高亮的文字，不借用相邻字符。
    if not marked then
      local row = math.min(spans[1][1], api.nvim_buf_line_count(e.buf) - 1)
      api.nvim_buf_set_extmark(e.buf, ns, row, 0, { virt_text = { { " − ", group } } })
    end
  end,
})
