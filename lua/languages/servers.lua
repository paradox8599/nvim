-- 预设管理的语言服务。默认包名与服务名相同，命令名默认与包名相同。
-- requires 是安装前提；companion 可以并行安装，只在启动时检查。
-- project_bin 从工作区根目录向上查找 node_modules/.bin；external_format 表示由预设接管格式化。
return {
  -- Lua 和 Python。
  lua_ls = { package = "lua-language-server", external_format = true },
  ty = {},
  basedpyright = { cmd = "basedpyright-langserver" },
  pyright = { cmd = "pyright-langserver" },
  pyrefly = {},
  ruff = {},

  -- 索引服务。Rust 和 Go 的项目识别与安装都需要对应工具链。
  rust_analyzer = { package = "rust-analyzer", requires = "cargo" },
  gopls = { requires = "go" },
  clangd = {},
  nixd = { system = true },

  -- Shell、容器和配置文件。
  bashls = { package = "bash-language-server", external_format = true },
  dockerls = { package = "dockerfile-language-server", cmd = "docker-langserver" },
  docker_compose_language_service = {
    package = "docker-compose-language-service",
    cmd = "docker-compose-langserver",
    external_format = true,
  },
  taplo = {},
  tombi = {},
  jsonls = {
    package = "json-lsp",
    cmd = "vscode-json-language-server",
    project_bin = true,
    external_format = true,
  },
  yamlls = { package = "yaml-language-server", project_bin = true, external_format = true },

  -- Web 服务。vtsls 只为 Vue 的脚本提供 TypeScript 插件支持。
  tsc = { project_bin = true, external_format = true },
  denols = { package = "deno" },
  biome = { project_bin = true },
  eslint = { package = "eslint-lsp", cmd = "vscode-eslint-language-server", project_bin = true },
  oxlint = { project_bin = true },
  html = { package = "html-lsp", cmd = "vscode-html-language-server", project_bin = true },
  cssls = { package = "css-lsp", cmd = "vscode-css-language-server", project_bin = true },
  tailwindcss = { package = "tailwindcss-language-server", project_bin = true },
  vue_ls = { package = "vue-language-server", companion = "vtsls" },
  vtsls = { companion = "vue-language-server" },
  svelte = { package = "svelte-language-server", cmd = "svelteserver", project_bin = true },
  astro = { package = "astro-language-server", cmd = "astro-ls", project_bin = true },
}
