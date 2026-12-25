-- 语言预设。每个文件只选一个主服务、一个检查器和一个格式化器，安装情况不参与排序。
local M = {}

-- 同一项目可以在子目录另选工具，查到仓库根目录为止。
local function find(dir, names)
  local root = vim.fs.root(dir, ".git")
  return vim.fs.find(names, {
    path = dir,
    upward = true,
    stop = root and vim.fs.dirname(root),
  })[1]
end

-- 只读配置数据，不执行项目中的脚本。
local function read(path)
  local file = io.open(path, "r")
  if not file then return "" end
  local text = file:read "*a"
  file:close()
  return text
end

-- 只识别 pyproject.toml 里的 [tool.工具名] 及其子段，避免误把其他工具的配置当成预设。
local function tool_sections(path)
  local toml = "\n" .. read(path)
  local sections = {}
  for name in toml:gmatch "\n%s*%[tool%.([%w_%-]+)[%.%]]" do
    sections[name] = true
  end
  return sections, toml
end

-- Python 默认用 ty 做类型分析，Ruff 检查和格式化。项目指定 Black 时保留 Ruff 检查。
function M.python(dir)
  local path = find(dir, { "ty.toml", "pyrefly.toml", "pyrightconfig.json", "pyproject.toml" })
  local tools = { server = "ty", lint = "ruff", format = "ruff_format" }
  if not path then return tools end

  local file = vim.fs.basename(path)
  if file == "pyrightconfig.json" then
    tools.server = "pyright"
  elseif file == "pyrefly.toml" then
    tools.server = "pyrefly"
  elseif file == "pyproject.toml" then
    -- 多个配置段共存时按这里的顺序选，不受 TOML 中的书写顺序影响。
    local sections, toml = tool_sections(path)
    for _, name in ipairs { "ty", "basedpyright", "pyrefly", "pyright" } do
      if sections[name] then
        tools.server = name
        break
      end
    end
    if sections.black and not toml:find "\n%s*%[tool%.ruff%.format%]" then
      tools.format = "black"
    end
  end
  return tools
end

-- 复用 Conform 对 .prettierrc 和 package.json 等的识别，同时返回仓库边界。
local function prettier_root(dir, buf)
  local prettier = require("languages.format").get_formatter_info("prettier", buf).cwd
  local root = vim.fs.root(dir, ".git")
  if root and prettier and #prettier < #root then prettier = nil end
  return prettier, root
end

-- Markdown 从文档所在目录向上查找。同目录优先 rumdl，其次 mdformat、Prettier。
function M.markdown(dir, buf)
  local prettier, root = prettier_root(dir, buf)
  vim.b[buf].rumdl_config = nil
  for parent in vim.fs.parents(vim.api.nvim_buf_get_name(buf)) do
    -- 记录命中的配置路径，让格式化与工具选择使用同一份配置。
    for _, name in ipairs { ".rumdl.toml", "rumdl.toml", ".config/rumdl.toml", "pyproject.toml" } do
      local path = vim.fs.joinpath(parent, name)
      if
        vim.fn.filereadable(path) == 1
        and (name ~= "pyproject.toml" or tool_sections(path).rumdl)
      then
        vim.b[buf].rumdl_config = path
        return { format = "rumdl" }
      end
    end
    if vim.fn.filereadable(vim.fs.joinpath(parent, ".mdformat.toml")) == 1 then
      return { format = "mdformat" }
    end
    if parent == prettier then return { format = "prettier" } end
    if parent == root then break end
  end
  -- 没有项目约定时只使用 rumdl 格式化，不启用检查器。
  return { format = "rumdl" }
end

-- Web 格式化优先服从最近的项目配置。
local function web(dir, buf, default)
  local prettier = prettier_root(dir, buf)
  local biome = find(dir, { "biome.json", "biome.jsonc", ".biome.json", ".biome.jsonc" })
  if not biome or (prettier and #prettier > #vim.fs.dirname(biome)) then
    return { format = prettier and "prettier" or default }
  end

  -- 同目录优先 Biome。项目明确关闭某项时不启用该能力，也不擅自换用其他格式化器。
  local text = read(biome)
  local ok, config = pcall(vim.json.decode, text, { skip_comments = true })
  -- JSONC 可以在最后一项后留逗号，vim.json.decode 默认不接受。
  if not ok then
    ok, config = pcall(vim.json.decode, text:gsub(",%s*([}%]])", "%1"), { skip_comments = true })
  end
  if not ok or type(config) ~= "table" then config = {} end
  local tools = {}
  if vim.tbl_get(config, "linter", "enabled") ~= false then tools.lint = "biome" end
  if vim.tbl_get(config, "formatter", "enabled") ~= false then
    tools.format = "biome"
  elseif prettier then
    tools.format = "prettier"
  else
    tools.format = false
  end
  return tools
end

local function script(dir, buf, default)
  local tools = web(dir, buf, default)
  -- Biome 未接管检查时，按最近的配置选择一个 JS 检查器，同目录优先 Oxlint。
  if not tools.lint then
    local lint = find(dir, {
      ".oxlintrc.json",
      ".oxlintrc.jsonc",
      "oxlint.config.ts",
      "eslint.config.js",
      "eslint.config.mjs",
      "eslint.config.cjs",
      "eslint.config.ts",
      "eslint.config.mts",
      "eslint.config.cts",
      ".eslintrc",
      ".eslintrc.js",
      ".eslintrc.cjs",
      ".eslintrc.json",
      ".eslintrc.yml",
      ".eslintrc.yaml",
    })
    if lint then tools.lint = vim.fs.basename(lint):find "oxlint" and "oxlint" or "eslint" end
  end
  return tools
end

-- 沿用 TypeScript 7 的内置语言服务，Deno 项目交给 Deno 自己处理。
local function typescript(dir, buf)
  local root = find(dir, {
    "deno.json",
    "deno.jsonc",
    "deno.lock",
    "package-lock.json",
    "pnpm-lock.yaml",
    "yarn.lock",
    "bun.lock",
    "bun.lockb",
  })
  if root and vim.startswith(vim.fs.basename(root), "deno.") then return { server = "denols" } end
  local tools = script(dir, buf, "prettier")
  tools.server = "tsc"
  return tools
end
for _, ft in ipairs { "javascript", "javascriptreact", "typescript", "typescriptreact" } do
  M[ft] = typescript
end

-- JSON 和 JSONC 共用规范补全与校验，格式化仍按项目选择 Biome 或 Prettier。
function M.json(dir, buf)
  local tools = web(dir, buf, false)
  tools.server = "jsonls"
  return tools
end
M.jsonc = M.json

-- YAML 及其专用文件类型共用 yamlls；只有项目配置了 Prettier 才启用格式化。
local function yaml(dir, buf)
  return { server = "yamlls", format = prettier_root(dir, buf) and "prettier" or false }
end
for _, ft in ipairs { "yaml", "yaml.docker-compose", "yaml.gitlab", "yaml.helm-values" } do
  M[ft] = yaml
end

-- 这些文件只在项目配置了 Web 工具时接入。
for _, ft in ipairs { "css", "graphql", "html" } do
  M[ft] = web
end

for _, ft in ipairs { "vue", "svelte", "astro" } do
  M[ft] = script
end

-- LuaLS 负责代码理解，StyLua 只作为命令行格式化器。
function M.lua() return { server = "lua_ls", format = "stylua" } end

return M
