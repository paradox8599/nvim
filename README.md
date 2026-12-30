# Neovim

用于 Markdown 写作和代码编辑的个人配置，采用 Catppuccin Mocha 主题。
补全、诊断、语言服务和撤销树均使用 Neovim 原生功能。

阅读 Markdown 时默认渲染全文，进入插入模式只展开当前块的源码。

![Markdown 阅读视图：章节、任务列表和代码块](docs/assets/markdown.png)

<details>
<summary>查看代码编辑与文件树</summary>

![Lua 代码编辑、文件标签与 Neo-tree](docs/assets/code.png)

</details>

## 安装

需要 **Neovim 0.13+** 和 **Git**，首次启动需能访问 GitHub。建议使用 Nerd Font 显示图标。

已有配置请用[并行安装](docs/setup.md#并行安装)，避免覆盖现有目录。
旧版配置见 [AstroNvim 分支](https://github.com/paradox8599/nvim/tree/astronvim)。

在 macOS、Linux 或 WSL 中运行：

```sh
git clone https://github.com/paradox8599/nvim.git "${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
nvim
```

<details>
<summary>Windows PowerShell</summary>

```powershell
$base = $env:XDG_CONFIG_HOME
if (-not $base) { $base = $env:LOCALAPPDATA }
git clone https://github.com/paradox8599/nvim.git (Join-Path $base 'nvim')
nvim
```

</details>

首次启动会安装锁定版本的插件。运行 `:checkhealth config` 检查环境，按需补齐[外部工具和剪贴板支持](docs/setup.md)。

## 上手

按 `Space`、`g`、`[` 或 `]` 后稍等即可看到按键提示。**`Space fk`** 可搜索快捷键。

打开这份 README，依次按 `Space`、`f`、`s` 搜索标题，回车跳转。`Space f Enter` 可继续上次搜索。

| 操作 | 按键 |
| --- | --- |
| 查文件、搜正文、看当前目录的最近文件 | `Space ff`、`Space fw`、`Space fo` |
| 开关文件树、切换树与编辑窗口 | `Space e`、`Space o` |
| 切换文件、回到上个文件 | `Tab` / `Shift-Tab`、`Space k` |
| 保存、关闭文件、退出 | `Ctrl-s`、`Space c`、`Space Q` |
| 查看当前行诊断、回看通知 | `gl`、`Space fn` |

### 编辑习惯

- `j` / `k` 按屏幕行移动，`gj` / `gk` 和带次数的 `5j` / `5k` 按实际行移动。
- 补全时用 `Ctrl-n` / `Ctrl-p` 选择候选项，`Ctrl-y` 确认，`Enter` 换行。
- `Space lf` 手动格式化，右下角显示工具和结果。保存时不自动格式化。

### Markdown

- 插入模式下，在空列表项末尾按 `Tab` 增加一级缩进，按 `Shift-Tab` 减少一级缩进。
- 普通模式下按 `Enter` 跟随链接，`Space mb` 查反向链接，`Space mc` 检查本地链接。
- `Space mt` 查本文未完成的任务，`Space mT` 查整个项目。在任务框上按 `Ctrl-a` 切换勾选。
- `Space mp` 粘贴截图并插入相对链接，`Space mi` 预览图片。
- `Space um` 切换所有 Markdown 文档的渲染状态。

### 代码与 Git

- `gd` 跳到定义，`grr` 查引用。支持语法对象时，`]f` 跳到下一个函数，`vaf` 选中整个函数。
- `]g` 跳到下一处改动，`Space gp` 预览，`Space gs` 暂存或取消暂存。可视模式下只处理选中的行。

## 语言工具

打开文件时根据[语言预设](lua/languages/presets.lua)和项目配置选择工具，按需通过 Mason 安装。
`Space li` 查看语言服务，`Space tm` 打开 Mason。

| 文件或项目 | 常用工具 |
| --- | --- |
| Markdown | rumdl、mdformat 或 Prettier |
| Lua | LuaLS、StyLua |
| Python | ty、Ruff |
| JS / TS、Vue、Svelte、Astro | TypeScript 7+、框架语言服务、Prettier、Biome、ESLint、Oxlint |
| HTML / CSS、JSON、YAML、Shell、TOML、Docker | 对应语言服务，按项目选择检查和格式化工具 |
| Rust、Go、C / C++、Nix | rust-analyzer、gopls、clangd、nixd |

语言服务和格式化器可能运行项目内的程序，打开陌生项目时请留意。

安装 [deps-lsp](docs/setup.md#依赖版本检查) 后会自动查询依赖版本。
**私有包名也可能发往公共仓库。** 如需关闭，请在打开依赖清单前按 `Space up`。

## 维护

拉取配置后重启即可。lazy.nvim 会按 [lazy-lock.json](lazy-lock.json) 同步插件，不自动升级。
手动更新、配置入口和测试见[维护指南](docs/maintenance.md)。
