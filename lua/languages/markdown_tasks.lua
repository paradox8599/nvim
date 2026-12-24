-- 筛选 Markdown 未完成的任务。按语法识别复选框，跳过代码示例和已完成项。
local api = vim.api
local project = require "languages.markdown_project"
local query = vim.treesitter.query.parse("markdown", "(task_list_marker_unchecked) @task")

return function(workspace)
  local items = {}
  local function collect(doc)
    local tree = vim.treesitter.get_string_parser(doc.text, "markdown"):parse()[1]
    for _, marker in query:iter_captures(tree:root(), doc.text) do
      local row, col, offset = marker:start()
      local line = vim.trim(doc.text:match("[^\n]*", offset + 1))
      table.insert(items, {
        file = doc.path,
        buf = doc.buf,
        pos = { row + 1, col },
        text = line .. " " .. doc.path,
        line = line,
      })
    end
  end

  -- Picker 使用缓冲区预览未保存的版本，回车直接落在任务框上，可用 Ctrl-a 勾选。
  local function show(root)
    if #items == 0 then return vim.notify "No open tasks" end
    require("plugins.snacks").picker.pick("markdown_tasks", {
      title = workspace and "Project tasks" or "Document tasks",
      cwd = root,
      items = items,
      format = "file",
      win = { preview = { wo = { foldenable = false, wrap = true } } },
    })
  end
  if workspace then return project.scan("[ ]", collect, show) end
  local buf = api.nvim_get_current_buf()
  local path = api.nvim_buf_get_name(buf)
  collect { buf = buf, path = path, text = project.read(path, buf) }
  show()
end
