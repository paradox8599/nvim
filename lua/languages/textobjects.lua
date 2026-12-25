-- 首次高亮普通文件时加载查询规则，选择时允许向前找到下一个对象。
require("nvim-treesitter-textobjects").setup { select = { lookahead = true } }

local map = require "lib.map"

return function(buf, lang)
  local ok, query = pcall(vim.treesitter.query.get, lang, "textobjects")
  if not ok then
    vim.notify_once(lang .. " · Text objects unavailable: " .. query, vim.log.levels.WARN)
    return
  end
  if not query then return end

  local captures = {}
  for _, name in ipairs(query.captures) do
    captures[name] = true
  end

  -- 保留文件类型自己的局部映射，例如 Markdown 用 ic/ac 选代码块。
  local existing, undo = {}, {}
  local function bind(modes, lhs, capture, module, method, desc)
    if not captures[capture] then return end
    local function run() require("nvim-treesitter-textobjects." .. module)[method]("@" .. capture) end
    for mode in modes:gmatch "." do
      if not existing[mode] then
        existing[mode] = {}
        for _, key in ipairs(vim.api.nvim_buf_get_keymap(buf, mode)) do
          existing[mode][key.lhs] = true
        end
      end
      if not existing[mode][lhs] then
        map(mode, lhs, run, desc, buf)
        table.insert(undo, ("silent! %sunmap <buffer> %s"):format(mode, lhs))
      end
    end
  end

  local function object(key, kind, name)
    name = name or kind
    bind("xo", "i" .. key, kind .. ".inner", "select", "select_textobject", "Inside " .. name)
    bind("xo", "a" .. key, kind .. ".outer", "select", "select_textobject", "Around " .. name)
  end
  object("f", "function")
  object("k", "block")
  object("a", "parameter", "argument")
  object("c", "class")
  object("o", "loop")
  object("?", "conditional")

  -- 参数的 outer 可能包含逗号，跳转和交换只取参数本身。
  local function navigate(key, capture, name)
    local upper = key:upper()
    bind("nxo", "]" .. key, capture, "move", "goto_next_start", "Next " .. name .. " start")
    bind("nxo", "[" .. key, capture, "move", "goto_previous_start", "Previous " .. name .. " start")
    bind("nxo", "]" .. upper, capture, "move", "goto_next_end", "Next " .. name .. " end")
    bind("nxo", "[" .. upper, capture, "move", "goto_previous_end", "Previous " .. name .. " end")
    bind("n", ">" .. upper, capture, "swap", "swap_next", "Swap with next " .. name)
    bind("n", "<" .. upper, capture, "swap", "swap_previous", "Swap with previous " .. name)
  end
  navigate("f", "function.outer", "function")
  navigate("k", "block.outer", "block")
  navigate("a", "parameter.inner", "argument")

  if #undo > 0 then
    vim.b[buf].undo_ftplugin = (vim.b[buf].undo_ftplugin or "") .. "\n" .. table.concat(undo, "\n")
  end
end
