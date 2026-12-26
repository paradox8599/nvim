-- Markdown 本地图片管理。只在手动调用时扫描，按实际路径区分各目录中的同名图片。
local uv, fs = vim.uv, vim.fs
local link = require "languages.markdown_link"
local project = require "languages.markdown_project"

-- 交给文件系统判断大小写和目录别名。不同卷上的 inode 可能相同。
local function identity(path)
  local stat = uv.fs_stat(path)
  if not stat or stat.type ~= "file" then return end
  if stat.ino == 0 or stat.ino >= 2 ^ 53 then return uv.fs_realpath(path) end
  return ("%d:%d"):format(stat.dev, stat.ino)
end

-- 只列出当前文档旁 assets/ 的候选图片；其他 Markdown 文档有引用时排除。
return function()
  local dir = fs.joinpath(vim.fn.expand "%:p:h", "assets")
  if vim.fn.isdirectory(dir) == 0 then return vim.notify "No assets directory beside this file" end
  local candidates = {}
  for name, kind in fs.dir(dir) do
    if kind == "file" and link.is_image(name) then
      local path = fs.joinpath(dir, name)
      local key = identity(path)
      if key then candidates[key] = path end
    end
  end
  project.scan("]", function(doc)
    link.references(doc, function(path)
      local key = identity(path)
      if key then candidates[key] = nil end
    end)
  end, function()
    local files = vim.tbl_values(candidates)
    if #files == 0 then return vim.notify "No unreferenced images found" end
    table.sort(files)
    vim.ui.select(files, {
      prompt = "No Markdown references · Preview image",
      format_item = function(path) return fs.basename(path) end,
    }, function(path)
      if path then link.show_image(path) end
    end)
  end)
end
