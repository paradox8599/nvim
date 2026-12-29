# 环境与排查

[返回 README](../README.md) · [插件与配置维护](maintenance.md)

## 并行安装

以下命令将这份配置安装到 `nvim-new`，请先确认该目录不存在。
`NVIM_APPNAME` 会隔离配置、插件、Mason 工具、状态和缓存。

### macOS / Linux / WSL

```sh
git clone https://github.com/paradox8599/nvim.git "${XDG_CONFIG_HOME:-$HOME/.config}/nvim-new"
alias nn='NVIM_APPNAME=nvim-new nvim'
nn
```

把 `alias` 那行加到 `~/.zshrc` 或 `~/.bashrc`，以后就能直接用 `nn`。

### Windows PowerShell

```powershell
$base = $env:XDG_CONFIG_HOME
if (-not $base) { $base = $env:LOCALAPPDATA }
git clone https://github.com/paradox8599/nvim.git (Join-Path $base 'nvim-new')
function nn {
    $old = $env:NVIM_APPNAME
    try { $env:NVIM_APPNAME = 'nvim-new'; nvim @args }
    finally { $env:NVIM_APPNAME = $old }
}
nn
```

把 `function nn { ... }` 加到 `$PROFILE` 即可长期使用。
下文的终端命令也请将 `nvim` 换成 `nn`。

## 环境自检

运行 `:checkhealth config`。它会检查版本和可执行文件，不会安装软件。
优先处理 `ERROR`，再根据需要处理 `WARNING` 和可选工具提示。

| 遇到的问题 | 从这里查 |
| --- | --- |
| 加载了其他配置 | `:echo stdpath('config')` 确认配置目录 |
| 无法进入编辑器 | 终端运行 `nvim -u NONE "+checkhealth config"`，跳过 `init.lua`。不要加 `--clean`，它会跳过配置目录 |
| 插件安装中断 | 确认能访问 GitHub，重启后在 `:Lazy` 查看进度和错误 |
| 语法高亮缺失 | `:TSLog` 查看解析器安装日志 |
| 补全或格式化不可用 | `:lua vim.print(vim.b.language_tools)` 查看预设，`:checkhealth vim.lsp` 查看已连接的服务 |
| 语言工具安装失败 | `:MasonLog` 查看原因，补齐依赖后在 `:Mason` 重试 |

文件达到 10,000 行或 256 KiB 时，会跳过 Tree-sitter 高亮和自动配对，减少大文件的编辑开销。

## 按需安装工具

| 功能 | 前置条件 |
| --- | --- |
| 全文搜索、TODO、Markdown 项目扫描 | ripgrep（`rg`），项目替换需要 14+。文件名搜索还可用 `fd` / `fdfind` |
| 安装 Tree-sitter 解析器 | `curl`、`tar`、C 编译器和 `tree-sitter` CLI 0.26.1+。缺少 CLI 时会尝试通过 Mason 安装，系统已有旧版时需升级 |
| Mason 下载与解压 | macOS、Linux、WSL 需要 `curl` 或 `wget`、`tar`、`gzip`、`unzip`；Windows 需要 PowerShell、`tar` 和 7-Zip（`7z`）等解压工具 |
| Web、JSON、YAML、Shell | 通过 npm 安装的工具需要 Node.js 和 npm |
| Python、mdformat | Python 3、`venv`、`pip`。部分 Linux 发行版需单独安装 `python3-venv` |
| Rust、Go、Nix | 分别由系统或开发环境提供 `cargo`、`go`、`nixd` |
| 浮动终端 | 按需安装 `lazygit`、`yazi`、`lazydocker`、`bottom`（命令 `btm`） |

macOS 可安装 Xcode Command Line Tools，Linux 和 WSL 可用 Clang 或 GCC。
Windows 使用 MSVC 时请从开发者终端启动，确保能找到 `cl`。

## 剪贴板与图片

`Space y` / `Space p` 通过 `+` 寄存器读写文本。`Space mp` 另行读取截图，
写入文档旁的 `assets/` 目录。如果该目录是符号链接，操作会停止。

| 环境 | 文本 | 截图 |
| --- | --- | --- |
| macOS | `pbcopy`、`pbpaste` | `osascript`，兼容 TIFF |
| Linux / Wayland | `wl-clipboard` | `wl-paste`，按 `WAYLAND_DISPLAY` 选择 |
| Linux / X11 | `xclip` 或 `xsel` | `xclip` |
| Windows | `win32yank.exe` 或 `clip` 与 PowerShell | Windows PowerShell 的 `powershell.exe` |
| WSL | WSLg 下的 `wl-clipboard` 或 `win32yank.exe` | 从 Windows 宿主读取，需开启互操作并能找到 `powershell.exe`，不会回退到 WSLg |

`Space mi` 在支持 Kitty 图形协议的终端内预览图片，其他终端用系统默认应用打开。
预览非 PNG 图片建议安装 ImageMagick，Windows 请确认能调用 `magick`。
链接补全使用 `assets/shot.png` 这样的相对路径。

### Yazi 图片预览

`Space tw` 在当前窗口的工作目录打开 Yazi，`Space tW` 在当前文件所在目录打开。
没有可用的文件目录时，`Space tW` 也使用窗口工作目录。
按 `j` / `k` 切换预览，按 `q` 返回。图片只在 Neovim 浮窗内显示，其他 Herdr 面板保持可见。

图片预览需要支持 Kitty 图形协议的终端和 ImageMagick（`magick`）。
Yazi 生成最长边不超过 640 像素的缩略图，Neovim 负责显示。动图只显示首帧。
在 WezTerm 中新连接 Herdr 时，第一张图片可能需要等约 3 秒。

这两个快捷键都会加载[专用预览器](../yazi/plugins/nvim-image.yazi/main.lua)。
如果已有 Yazi 配置目录、设置了 `YAZI_CONFIG_HOME` 或缺少上述依赖，
Yazi 会沿用原有预览方式，可安装 `chafa` 显示字符缩略图。

## 依赖版本检查

手动安装 [deps-lsp][deps] 到 `PATH`，已验证 8.0.0。
打开 `package.json`、`Cargo.toml`、`pyproject.toml` 等[依赖清单][manifests]时会自动联网查询。

[deps]: https://github.com/bug-ops/deps-lsp/releases/tag/v8.0.0
[manifests]: ../lua/languages/dependencies.lua

**私有包名也可能发往公共仓库。** 要避免查询，请在打开清单前按 `Space up`。
`Space uH` 仅隐藏行内提示，查询仍会继续。以下开关在重启后恢复默认。

| 按键 | 默认 | 作用 |
| --- | --- | --- |
| `Space up` | 开 | 启停 deps-lsp |
| `Space uo` | 关 | 向 OSV.dev 查询已知漏洞 |
| `Space uS` | 关 | 按 `K` 时向 deps.dev 查询 OpenSSF 评分和构建来源 |

`↑` 表示候选版本在声明范围内，`↗` 表示超出范围，`·` 表示无法判断。
标记不限制更新菜单。`catalog:` 的范围见 `pnpm-workspace.yaml`。

在依赖上按 `K` 看详情，`Space la` 选版本。保存后用项目的包管理器同步锁文件。
