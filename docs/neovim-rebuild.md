# 从原版 Neovim 开始：调研与功能清单

2026-12-19 · macOS · 当前配置 `8097474` · Neovim 0.13.0

目标是从空配置开始，只恢复仍有需求的功能，保持轻量、易懂、易改。**已决定的是从头配、逐项讨论。** 文中列出的插件、按键和方案都是现状或候选项，尚未决定迁移。配置和提交历史能反映过去的选择，无法说明现在的使用频率。

## 两套配置如何并行

| | 当前配置 | 新配置 |
| --- | --- | --- |
| 仓库 | `~/.config/nvim` | `~/.config/nvim-new` |
| 启动 | `nvim` | `NVIM_APPNAME=nvim-new nvim` |
| 用途 | 保留日常环境，查阅已有行为和测试 | 从空仓库逐项尝试 |

`NVIM_APPNAME` 同时区分配置、数据、状态和缓存目录。新配置不会自动继承旧目录里 Mason 安装的工具、Tree-sitter 解析器或插件。系统和项目提供的可执行文件仍可共用。测试新配置时不要加 `--clean`，该参数会跳过用户配置。

## 现有配置和实测

[入口](../init.lua) → [lazy.nvim 和 AstroNvim](../lua/lazy_setup.lua) → [AstroCommunity 语言包](../lua/community.lua) → [个人插件配置](../lua/plugins/init.lua) → [启动后调整](../lua/polish.lua)。

- 本机安装 AstroNvim 6.1.1，配置约束 `^6`；调研时[上游](https://github.com/AstroNvim/AstroNvim/releases/tag/v7.1.3)已到 7.1.3。
- [锁文件](../lazy-lock.json)有 90 项，本机 lazy.nvim 实际注册 88 项，已安装的版本均与锁文件一致。插件目录约 456 MB，Mason 31 个工具约 1.8 GB，用户数据目录有 52 个 Tree-sitter 解析器。磁盘占用与运行时开销分开看。
- 导入 Astro、Lua、C/C++、Rust、TypeScript、Tailwind CSS、TOML、JSON、YAML、Python 等语言包；Windows 另有 C#，Linux 另有 Nix。外部工具依赖见 [README](../README.md)。

### 启动基线

| 首次打开 | `nvim --clean` | 现有配置 | 现有配置在 `VeryLazy` 后已加载的插件 |
| --- | ---: | ---: | ---: |
| 空启动 | 8 ms | 56 ms | 27 |
| Lua | 15 ms | 91 ms | 46 |
| Python | 43 ms | 160 ms | 52 |
| TypeScript | 13 ms | 193 ms | 45 |

本机模拟终端，禁用终端探测（`NVIM_NOTTYFAST=1`），隔离缓存和状态，限制网络和写入；每次新开进程，打开单行小文件，预热后取 7 次 `--startuptime` 首屏完成时间的中位数。插件数在另一个时间点采样。结果不包含所有语言服务就绪时间，也不代表大型项目中的输入延迟。

原版另加现有 TypeScript 解析器和高亮查询、调用 `vim.treesitter.start()`，5 次首屏中位数约 **98 ms**。原版默认并未做同等工作，不能把全部差值算到 AstroNvim 上。

### 实测发现的重叠与边界

1. **Python**：临时项目的同一缓冲区同时接入了 `basedpyright`、`pyrefly`、`ty`、`ruff` 和 `null-ls`。前三者类型检查职责重叠。只打开 `.py` 文件也加载了 DAP、DAP UI 等调试插件。可先选一个类型服务，再按需决定 Ruff 和调试支持。
2. **格式化和检查**：[Conform](../lua/plugins/lsp/conform.lua) 与 [nvim-lint](../lua/plugins/lsp/nvim-lint.lua) 注释写明要替换 none-ls，但运行时 `null-ls` 仍注册了 Black、isort、Prettier、Selene 和 StyLua。nvim-lint 最终的 `linters_by_ft` 为空。注册不代表每次保存都会运行。
3. **TypeScript**：最近的提交[关闭 vtsls](../lua/plugins/lsp/astrolsp.lua)并[要求 Mason 安装 tsc](../lua/plugins/tools/mason.lua)。临时项目中已确认 `tsc` 接入、`vtsls` 未启用。原版用本机 TypeScript 7.0.2 的 `tsc --lsp --stdio` 也返回相同的悬停类型。只验证了连接和悬停；本次 shell 的 `PATH` 没有 `tsc`，测试用的是 Mason 的可执行文件。
4. **文件树**：[Neo-tree](../lua/plugins/tools/neotree.lua) 通过重写全局 `require` 修补仓库根目录识别和未跟踪文件导航。此前换过 Snacks Explorer，又恢复了 Neo-tree。若需要文件树，先验证这些行为是否满足需求。
5. **Notebook**：[Jupytext 读写](../lua/polish.lua) 已独立于框架。[回归测试](../tests/notebook.lua) 在隔离的 Jupyter 数据目录中通过，覆盖保留输出、执行次数和元数据，读写失败保护，以及新建文件。

## Neovim 0.13 能直接提供什么

调研时 [0.13.0](https://github.com/neovim/neovim/releases/tag/v0.13.0) 是稳定版，本机版本相同。以下以该版本为准，未采用 nightly 特性。

| 功能 | 内置能力 | 还需要决定什么 |
| --- | --- | --- |
| 插件管理 | `vim.pack`、锁文件、版本约束、`:packupdate`、`:packdel` | 少量插件可先用内置管理；复杂的按事件加载要单独安排 |
| 语言服务 | `vim.lsp.config`、`vim.lsp.enable`、跳转、重命名、悬停、格式化、语义高亮 | 服务器需外装；可自己写配置或用 nvim-lspconfig 预设 |
| 补全和片段 | `autocomplete`、`vim.lsp.completion`、模糊匹配、文档预览、`vim.snippet` | LSP 自动触发默认看服务器触发字符；现有多源补全、灰字预览和片段库需单独比较 |
| 诊断 | 下划线、标记、虚拟文本和虚拟行、浮窗、`[d` / `]d`、Quickfix | 诊断来源、显示时机和详细程度 |
| 语法 | Tree-sitter 高亮、折叠、节点选择与跳转；自带 Lua、C、Markdown、Diff 等解析器 | TS、Python、Rust 等还需解析器和查询规则；可以先用传统语法高亮 |
| 文件和搜索 | 默认只读 `dir.lua`、`:find`、`:grep`、`:vimgrep`、Quickfix、`vim.fs.root()` | 交互式项目搜索、预览、文件操作和 Git 导航 |
| 编辑和界面 | `gc` / `gcc` 注释、多光标、持久撤销、EditorConfig、全局状态栏、终端、`gx`、`:restart`、Remote-SSH | 优先体验默认行为，留意下方的按键冲突 |

**按键冲突**：0.13 用 `Q` 添加或移除光标、`Ctrl-L` 清除多光标；当前分别用于[宏回放](../lua/plugins/editing/recorder.lua)和[向右切换窗口](../lua/plugins/ui/smart-splits.lua)。`gr` 查引用和手动删除的 `gra` / `grr` / `grn` 也要对照原生 LSP 映射。`<leader>f` 既是格式化键，又是搜索前缀。

## 逐项讨论的顺序建议

每项先确认实际场景，试一下原生行为，再决定是否保留旧按键、写少量配置或引入插件。

1. **基础编辑**：[行号、滚动、换行和剪贴板](../lua/plugins/core/astrocore.lua)。现有相对行号、`scrolloff=8`、代码不折行、Markdown 和纯文本折行；系统剪贴板分离，`<leader>y` 显式复制、`<leader>p` 粘贴时保留寄存器、`J` 保持光标。另有大文件保护和 `.dockerignore` 识别。
2. **按键与窗口**：空格 Leader、逗号 LocalLeader；`Tab` / `Shift-Tab`、`H` / `L` 切换缓冲区，`Ctrl-hjkl` 切窗、`Alt-hjkl` 调整大小。再看宏、多光标、书签、撤销、surround、配对、Dial 和 TreesJ。
3. **界面**：配色、状态栏、标签栏、图标。启动页、透明、光标动画、消息界面、Discord 状态按实际需求决定。
4. **查找与 Git**：[文件、项目和全文搜索](../lua/plugins/core/snacks.lua)，`<leader>ff` / `fw` / `fb`，文件树显示 `.env*`、`[g` / `]g` 跳转含未跟踪文件的改动；跨文件替换、Git 行级操作、Lazygit。
5. **编程**：先选常用语言，再逐个确认高亮、LSP、补全、诊断、格式化。当前手动格式化、关闭 Inlay Hints；[补全](../lua/plugins/core/blink.lua)用 `Ctrl-Y` 接受、回车不接受、Tab 跳片段。另有 [GraphQL 片段](../snippets/js.json)。
6. **专用工作流**：Notebook、Markdown、CSV、jq/yq、终端工具、Scratch、Overseer、调试器、OpenCode 等。跨平台需求也单独确认。

## 需要时再查的插件和资料

- [0.13 发布介绍](https://neovim.io/news/release-0.13/) · [版本变更与不兼容项](https://github.com/neovim/neovim/blob/v0.13.0/runtime/doc/news.txt) · [vim.pack](https://github.com/neovim/neovim/blob/v0.13.0/runtime/doc/pack.txt) · [LSP](https://github.com/neovim/neovim/blob/v0.13.0/runtime/doc/lsp.txt) · [Tree-sitter](https://github.com/neovim/neovim/blob/v0.13.0/runtime/doc/treesitter.txt)
- [nvim-lspconfig](https://github.com/neovim/nvim-lspconfig) 提供预设，旧的 `require("lspconfig")` 用法已弃用；[Mason](https://github.com/mason-org/mason.nvim) 管理工具安装。安装和启用可分别决定。
- [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter) 的 `main` 已重写，旧 `master` 冻结；避免照搬旧版教程。[blink.cmp](https://github.com/saghen/blink.cmp) 本机锁定 v1.10.2，调研时 v2 仍在破坏性开发阶段。
- 搜索和文件管理可比较 [Snacks](https://github.com/folke/snacks.nvim)、[mini.pick / mini.files](https://github.com/nvim-mini/mini.nvim)、[fzf-lua](https://github.com/ibhagwan/fzf-lua)、[Oil](https://github.com/stevearc/oil.nvim)。外部格式化可看 [Conform](https://github.com/stevearc/conform.nvim)，Git 行级操作可看 [Gitsigns](https://github.com/lewis6991/gitsigns.nvim) 或 mini.diff。
