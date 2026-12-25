-- Markdown 阅读时完整渲染，插入时只还原正在编辑的语法块。
local api = vim.api
local map = require "lib.map"
local ns = api.nvim_create_namespace "markdown-source"

-- 先配置再加载插件入口，确保第一个文件也使用相同的渲染规则。
vim.pack.add({
  {
    src = "https://github.com/MeanderingProgrammer/render-markdown.nvim",
    version = vim.version.range "8.x",
  },
}, { load = false })
local render = require "render-markdown"

-- 优先展开最近的容器，让列表符号和引用前缀也能编辑；普通正文只展开段落。
local blocks = {
  list_item = true,
  block_quote = true,
  pipe_table = true,
  fenced_code_block = true,
  indented_code_block = true,
  atx_heading = true,
  setext_heading = true,
}

-- 从 Markdown 主语法树定位，代码块内的 Lua 等嵌入语言不参与判断。
local function block(buf, row)
  local tree = vim.treesitter.get_parser(buf, "markdown"):parse()[1]
  -- 用行尾的内容判断归属，避免嵌套列表前的缩进被识别成上一项的延续。
  local col = math.max(#api.nvim_get_current_line() - 1, 0)
  local node = tree:root():named_descendant_for_range(row, col, row, col)
  local first, last = row, row
  while node do
    local kind = node:type()
    if blocks[kind] or kind == "paragraph" then
      -- 块结束在下一行，有时还包含下一项的缩进或引用前缀，不能将其一起展开。
      local start, _, stop = node:range()
      first, last = start, math.max(row, stop - 1)
      if blocks[kind] then break end
    end
    node = node:parent()
  end
  return first, last
end

-- 插件会记住已加载的缓冲区。改过文件类型后也要检查能否继续渲染。
local function supported(buf)
  return vim.bo[buf].filetype == "markdown"
    and vim.bo[buf].buftype == ""
    and vim.b[buf].ts_highlight
end

local function attach(ctx)
  local buf = ctx.buf
  -- 插件按光标上下的行数取消渲染。只修改当前缓冲区的配置，不影响其他文档。
  local conceal = require("render-markdown.state").get(buf).anti_conceal
  local previous, tick
  local function update(event)
    if event.event == "BufLeave" or vim.fn.mode() ~= "i" or not render.get(buf) then
      if previous then api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
      previous = nil
      return
    end
    -- 同一行内移动或重复收到编辑事件时无需再次解析。
    local row = api.nvim_win_get_cursor(0)[1] - 1
    local changed = api.nvim_buf_get_changedtick(buf)
    if row == previous and tick == changed then return end
    previous, tick = row, changed
    local first, last = block(buf, row)
    conceal.above, conceal.below = row - first, last - row
    -- 0.13 的 conceal=false 同时恢复块内其他行被原生高亮隐藏的链接、星号等。
    api.nvim_buf_set_extmark(buf, ns, first, 0, {
      id = 1,
      end_row = last + 1,
      end_col = 0,
      conceal = false,
      priority = 200,
    })
  end
  api.nvim_create_autocmd(
    { "ModeChanged", "CursorMovedI", "TextChangedI", "TextChangedP", "BufLeave" },
    { buffer = buf, callback = update }
  )

  -- 在任一 Markdown 文件中切换所有文档的渲染。
  local function bind() map("n", "<leader>um", render.toggle, "Toggle Markdown rendering", buf) end
  bind()
  api.nvim_create_autocmd("FileType", {
    buffer = buf,
    callback = function()
      if supported(buf) then
        bind()
        render.set_buf(render.get())
      else
        if vim.fn.maparg("<leader>um", "n", false, true).callback == render.toggle then
          vim.keymap.del("n", "<leader>um", { buf = buf })
        end
        render.buf_disable()
      end
    end,
  })

  -- 关闭渲染时插件只能清理可见窗口。后台文档再次显示时补上清理。
  api.nvim_create_autocmd("BufWinEnter", {
    buffer = buf,
    callback = function()
      if not render.get(buf) then render.buf_disable() end
    end,
  })
end

render.setup {
  -- 大文件已由 Tree-sitter 模块停用高亮；特殊窗口也不接管。
  ignore = function(buf) return not supported(buf) end,
  on = { attach = attach },
  -- 普通模式下光标经过链接、表格时保持原样。插入模式保留其余内容的渲染。
  render_modes = { "n", "c", "i", "ic", "ix" },
  win_options = { concealcursor = { rendered = "nc" } },
  anti_conceal = {
    disabled_modes = { "n", "c" },
    ignore = { code_background = false, indent = false, sign = false, virtual_lines = false },
  },
  -- 表格边框附着在表格内部，编辑时随表格消失，不占用相邻空行。
  pipe_table = { border_virtual = true },
  -- 不启动额外的公式转换工具。
  latex = { enabled = false },
}

-- 切换主题会清空上一套主题定义的高亮。先补齐新主题缺少的默认链接，再刷新组合色。
api.nvim_create_autocmd("ColorScheme", {
  callback = function()
    local colors = require "render-markdown.core.colors"
    colors.init()
    colors.reload()
  end,
})
vim.cmd.packadd "render-markdown.nvim"
