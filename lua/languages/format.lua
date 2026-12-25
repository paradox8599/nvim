-- 按需加载 Conform。项目检测和 :Format 共用它的格式化器定义。
vim.pack.add({ "https://github.com/stevearc/conform.nvim" }, { load = false })
local conform = require "conform"
local node = require "languages.node"

-- 只替换可执行文件的查找方式，保留 Conform 的参数和项目配置识别。
for _, name in ipairs { "prettier", "biome" } do
  conform.formatters[name] = {
    command = function(_, ctx) return (node.command(ctx.buf, name)) end,
  }
end

-- 通过标准输入格式化，不在项目内创建缓存。项目配置优先，不覆盖它的排版规则。
conform.formatters.rumdl = function(buf)
  local config = vim.b[buf].rumdl_config
  if config then return { append_args = { "--no-cache", "--config", config } } end
  return {
    append_args = {
      "--no-cache",
      -- 使用内置默认值，保留正文换行和代码块内容，不读取仓库外的配置。
      "--no-config",
      -- MD060 默认也接受紧凑表格，明确要求按显示宽度对齐各列。
      "--extend-enable",
      "MD060",
      "--config",
      'MD060.style="aligned"',
    },
  }
end

-- mdformat 读取标准输入时从工作目录查找 .mdformat.toml。
conform.formatters.mdformat = { cwd = function(_, ctx) return ctx.dirname end }

return conform
