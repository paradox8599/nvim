-- 语言预设。每个文件只选一个主服务、一个检查器和一个格式化器，按需添加框架支持。
local M = {}

-- 同一次预设选择共用仓库边界。下次打开文件时重新查找，避免沿用旧的项目结构。
local function project(dir, buf) return { dir = dir, buf = buf, repo = vim.fs.root(dir, ".git") } end

-- 子目录可以另选工具，向上查找时包含仓库根目录。
local function find(ctx, names)
  return vim.fs.find(names, {
    path = ctx.dir,
    upward = true,
    stop = vim.fs.dirname(ctx.repo),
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
  local path =
    find(project(dir), { "ty.toml", "pyrefly.toml", "pyrightconfig.json", "pyproject.toml" })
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

-- 复用 Conform 对 .prettierrc 和 package.json 等的识别，忽略仓库外的配置。
local function prettier_root(ctx)
  local prettier = require("languages.format").get_formatter_info("prettier", ctx.buf).cwd
  if ctx.repo and prettier and #prettier < #ctx.repo then return nil end
  return prettier
end

-- Markdown 从文档所在目录向上查找。同目录优先 rumdl，其次 mdformat、Prettier。
function M.markdown(dir, buf)
  local ctx = project(dir, buf)
  local prettier = prettier_root(ctx)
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
    if parent == ctx.repo then break end
  end
  -- 没有项目约定时只使用 rumdl 格式化，不启用检查器。
  return { format = "rumdl" }
end

-- 检查器从工作区根目录的 node_modules/.bin 启动。没有本地命令时以配置所在目录为根。
local function linter(buf, tools, name, config)
  local spec = require("languages.servers")[name]
  local _, root = require("languages.node").command(buf, spec.cmd or name)
  tools.lint, tools.lint_root = name, root or vim.fs.dirname(config)
end

-- Web 格式化优先服从最近的项目配置。
local function web(ctx, default)
  local prettier = prettier_root(ctx)
  local biome = find(ctx, { "biome.json", "biome.jsonc", ".biome.json", ".biome.jsonc" })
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
  if vim.tbl_get(config, "linter", "enabled") ~= false then
    linter(ctx.buf, tools, "biome", biome)
  end
  if vim.tbl_get(config, "formatter", "enabled") ~= false then
    tools.format = "biome"
  elseif prettier then
    tools.format = "prettier"
  else
    tools.format = false
  end
  return tools
end

local function script(ctx, default)
  local tools = web(ctx, default)
  -- Biome 未接管检查时，按最近的配置选择一个 JS 检查器，同目录优先 Oxlint。
  if not tools.lint then
    local lint = find(ctx, {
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
    if lint then
      linter(ctx.buf, tools, vim.fs.basename(lint):find "oxlint" and "oxlint" or "eslint", lint)
    end
  end
  return tools
end

-- 从依赖和配置文件识别框架。Tailwind v4 项目可以没有 tailwind.config.js。
local frameworks = {
  vue = { "vue", "nuxt", "@vitejs/plugin-vue" },
  astro = { "astro" },
  svelte = { "svelte", "@sveltejs/kit" },
  tailwind = { "tailwindcss", "@tailwindcss/vite", "@tailwindcss/postcss" },
}

local function uses(dir, manifest, framework)
  for _, ext in ipairs { "js", "ts", "mjs", "cjs", "mts", "cts" } do
    if vim.uv.fs_stat(vim.fs.joinpath(dir, framework .. ".config." .. ext)) then return true end
  end
  for _, key in ipairs {
    "dependencies",
    "devDependencies",
    "peerDependencies",
    "optionalDependencies",
  } do
    local deps = manifest[key]
    if type(deps) == "table" then
      for _, dep in ipairs(frameworks[framework]) do
        if deps[dep] then return true end
      end
    end
  end
end

-- 组件和 Tailwind 可以属于不同的工作区。每层只读取一次 package.json，不执行项目代码。
local function frontend(ctx, tools, framework)
  local extra = {}
  for dir in vim.fs.parents(vim.api.nvim_buf_get_name(ctx.buf)) do
    local manifest = {}
    local text = read(vim.fs.joinpath(dir, "package.json"))
    if text ~= "" then
      local ok, data = pcall(vim.json.decode, text)
      if ok and type(data) == "table" then manifest = data end
    end
    if framework and not tools.root and uses(dir, manifest, framework) then
      tools.server = framework == "vue" and "vue_ls" or framework
      tools.root = dir
      -- Vue 的脚本部分需要单独的 TypeScript 插件宿主。
      if framework == "vue" then extra.vtsls = dir end
    end
    if not extra.tailwindcss and uses(dir, manifest, "tailwind") then extra.tailwindcss = dir end
    if dir == ctx.repo or (extra.tailwindcss and (not framework or tools.root)) then break end
  end
  if next(extra) then tools.extra = extra end
  return tools
end

-- 沿用 TypeScript 7 的内置语言服务，Deno 项目交给 Deno 自己处理。
local function typescript(dir, buf)
  local ctx = project(dir, buf)
  local marker = find(ctx, {
    "deno.json",
    "deno.jsonc",
    "deno.lock",
    "package-lock.json",
    "pnpm-lock.yaml",
    "yarn.lock",
    "bun.lock",
    "bun.lockb",
  })
  if marker and vim.startswith(vim.fs.basename(marker), "deno.") then
    return { server = "denols" }
  end
  local tools = script(ctx, "prettier")
  tools.server = "tsc"
  -- 优先使用锁文件所在目录，再用仓库根目录；仓库外才回退到最近的 package.json。
  tools.root = vim.fs.dirname(marker) or ctx.repo or vim.fs.root(dir, "package.json") or dir
  return frontend(ctx, tools)
end
for _, ft in ipairs { "javascript", "javascriptreact", "typescript", "typescriptreact" } do
  M[ft] = typescript
end

-- JSON 和 JSONC 共用规范补全与校验，格式化仍按项目选择 Biome 或 Prettier。
function M.json(dir, buf)
  local tools = web(project(dir, buf), false)
  tools.server = "jsonls"
  return tools
end
M.jsonc = M.json

-- YAML 及其专用文件类型共用 yamlls；只有项目配置了 Prettier 才启用格式化。
local function yaml(dir, buf)
  return { server = "yamlls", format = prettier_root(project(dir, buf)) and "prettier" or false }
end
for _, ft in ipairs { "yaml", "yaml.gitlab", "yaml.helm-values" } do
  M[ft] = yaml
end

-- Compose 沿用 YAML 的格式化策略，只连接专用语言服务。
M["yaml.docker-compose"] = function(dir, buf)
  local tools = yaml(dir, buf)
  tools.server = "docker_compose_language_service"
  return tools
end
function M.dockerfile() return { server = "dockerls" } end

-- HTML 和 CSS 优先使用项目指定的格式化器；SCSS / Less 不交给 Biome。
function M.graphql(dir, buf) return web(project(dir, buf)) end
for _, ft in ipairs { "html", "css", "scss", "less" } do
  M[ft] = function(dir, buf)
    local ctx = project(dir, buf)
    local tools
    if ft == "scss" or ft == "less" then
      tools = { format = prettier_root(ctx) and "prettier" or nil }
    else
      tools = web(ctx)
    end
    tools.server = ft == "html" and "html" or "cssls"
    return frontend(ctx, tools)
  end
end

-- 单独查看组件时不安装框架服务。
for _, ft in ipairs { "vue", "svelte", "astro" } do
  M[ft] = function(dir, buf)
    local ctx = project(dir, buf)
    return frontend(ctx, script(ctx), ft)
  end
end

-- ShellCheck 由 bashls 调用，shfmt 只负责手动格式化。
function M.sh() return { server = "bashls", lint = "shellcheck", format = "shfmt" } end
M.bash = M.sh

-- Taplo 已停止维护。有 Taplo 配置的项目仍遵循原有约定。
function M.toml(dir)
  local config = find(project(dir), { "tombi.toml", "taplo.toml", ".taplo.toml" })
  if config and vim.fs.basename(config) ~= "tombi.toml" then return { server = "taplo" } end
  return { server = "tombi" }
end

-- 重型索引服务只在对应项目中启动，普通 Git 仓库本身不算项目标记。
function M.rust(dir)
  if not find(project(dir), { "Cargo.toml", "rust-project.json" }) then return {} end
  return { server = "rust_analyzer" }
end
function M.go(dir)
  if not find(project(dir), { "go.mod", "go.work" }) then return {} end
  return { server = "gopls" }
end
M.gomod, M.gowork, M.gotmpl = M.go, M.go, M.go

local function clang(dir)
  local config = find(project(dir), {
    ".clangd",
    "compile_commands.json",
    "compile_flags.txt",
    "CMakeLists.txt",
    "meson.build",
    "configure.ac",
    "Makefile",
    "build.ninja",
    "xmake.lua",
  })
  if not config then return {} end
  return { server = "clangd", root = vim.fs.dirname(config) }
end
for _, ft in ipairs { "c", "cpp", "c.doxygen", "cpp.doxygen", "objc", "objcpp", "cuda" } do
  M[ft] = clang
end

-- nixd 由 Nix 环境提供，不在打开文件时修改系统配置。
function M.nix() return { server = "nixd" } end

-- LuaLS 负责代码理解，StyLua 只作为命令行格式化器。
function M.lua() return { server = "lua_ls", format = "stylua" } end

return M
