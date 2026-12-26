# Neovim

以 Neovim 0.13 为基础的个人配置，日常用于 Markdown 和代码编辑。插件由 lazy.nvim 管理；补全、诊断、语言服务和撤销树都用 Neovim 自带的功能。

当前配置在默认分支 `main`，旧版 AstroNvim 保留在 `astronvim` 分支。

## 第一次启动

准备 **Neovim 0.13+** 和 **Git**，确认 `nvim --version` 和 `git --version` 能运行。建议终端使用 Nerd Font，以便显示文件图标和诊断标记。首次安装需能访问 GitHub。

下面的命令假设目标目录尚不存在。如果已有其他 Neovim 配置，请用后面的并行安装方式。

### macOS、Linux、WSL

```sh
git clone https://github.com/paradox8599/nvim.git "${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
nvim
```

### Windows PowerShell

```powershell
$base = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { $env:LOCALAPPDATA }
git clone https://github.com/paradox8599/nvim.git (Join-Path $base 'nvim')
nvim
```

### 与现有配置并行使用

将上面克隆命令的目标目录名从 `nvim` 改为 `nvim-new`，然后用 `nn` 启动。
`NVIM_APPNAME` 会隔离配置、插件、Mason 工具、状态和缓存。

在 `~/.zshrc` 或 `~/.bashrc` 中加入：

```sh
alias nn='NVIM_APPNAME=nvim-new nvim'
```

PowerShell 用户在 `$PROFILE` 中加入：

```powershell
function nn {
    $old = $env:NVIM_APPNAME
    try { $env:NVIM_APPNAME = 'nvim-new'; nvim @args }
    finally { $env:NVIM_APPNAME = $old }
}
```

新开终端后，将下面示例中的 `nvim` 命令换成 `nn`。

### 确认环境

1. 首次启动自动安装 [锁文件](lazy-lock.json) 指定的 lazy.nvim 和插件。安装中断时，重新启动会重试。用 `:Lazy` 查看进度和失败原因。
2. 执行 `:checkhealth config`，按实际需要补齐工具。若启动卡在插件安装前，先从终端运行 `nvim -u NONE "+checkhealth config"`，跳过 `init.lua`。不要加 `--clean`，它会跳过配置目录。
3. 用 `:echo stdpath('config')` 确认配置目录。在该目录运行 `nvim README.md` 打开本文，试试 `Space fs` 查标题、`Space fk` 查映射、`Space fn` 回看通知。

## 插件版本

启动时按 `lazy-lock.json` 对齐本机插件。拉取配置或回滚后重启即可，版本一致时不检查远程更新。启动同步不会改写仓库里的锁文件。插件放在 `stdpath('data')/lazy-native`，与旧 AstroNvim 的 `lazy` 目录分开。

- **查看与更新**：在 `:Lazy` 中按 `C` 检查更新，光标放在插件上按 `u` 更新单个，`U` 更新全部。验证后将锁文件随配置一起提交。
- **新增插件**：在 [插件声明](lua/config/plugins.lua) 中添加来源，重启后执行 `:Lazy install`，生成锁定版本，再重启。移除声明后可用 `:Lazy clean` 清理。
- **同步其他机器**：拉取配置后重新启动。不要用 `:Lazy sync` 代替，它还会更新插件。Mason 工具和 Tree-sitter 解析器独立管理。

## 外部依赖

`:checkhealth config` 只在调用时检查环境。`ERROR` 表示版本或插件安装的基础条件不满足，`WARNING` 标出受影响的功能。可选工具缺失只给出说明。它会查询 `rg` 和 `tree-sitter` 的版本，其他工具主要检查命令是否可见，不会试装软件或编译解析器。

| 要用的功能 | 需要准备 |
| --- | --- |
| 全文搜索、项目替换、TODO、Markdown 项目扫描 | 安装 ripgrep（命令 `rg`，项目替换要求 14+）。文件名搜索还可用 `fd` / `fdfind` |
| 安装新的 Tree-sitter 语法解析器 | `curl`、`tar`、C 编译器和 `tree-sitter` CLI 0.26.1+。缺少 CLI 时会尝试由 Mason 安装；系统已有旧版时需升级 |
| Mason 下载和解压 | macOS、Linux、WSL 准备 `curl` 或 `wget`、`tar`、`gzip`、`unzip`。Windows 准备 PowerShell、`tar` 和 7-Zip（`7z`）等解压工具 |
| Web、JSON、YAML 和 Shell 语言工具 | 通过 npm 安装的工具需要 Node.js 和 npm |
| 依赖版本检查（可选） | 从 [GitHub Releases](https://github.com/bug-ops/deps-lsp/releases/tag/v8.0.0) 下载 `deps-lsp` 并放入 `PATH`。已验证 8.0.0，Mason 不会自动安装 |
| Python 工具和 mdformat | Python 3，带 `venv` 和 `pip`。部分 Linux 发行版需单独装 `python3-venv` |
| 可选终端程序 | Git 界面 `lazygit`、文件管理器 `yazi`、容器管理 `lazydocker`、系统监视器 `bottom`（命令 `btm`）。Herdr 仅在其面板内启用 |

C 编译器可选 Clang 或 GCC。macOS 可安装 Xcode Command Line Tools；Windows 使用 MSVC 时从开发者终端启动，确保 `cl` 可用。WSL 请在 Linux 环境里准备开发工具。

### 剪贴板与图片

`Space y` / `Space p` 使用 Neovim 的 `+` 寄存器，`Space mp` 单独读取 PNG 截图。普通粘贴能用，不代表终端能读取图片。

| 环境 | 文本剪贴板 | Markdown 截图 |
| --- | --- | --- |
| macOS | 系统 `pbcopy`、`pbpaste` | 系统 `osascript`，兼容 TIFF |
| Linux / Wayland | `wl-clipboard` | `wl-paste`，按 `WAYLAND_DISPLAY` 选择 |
| Linux / X11 | `xclip` 或 `xsel` | `xclip` |
| Windows | `win32yank.exe` 或 `clip` 与 PowerShell | Windows PowerShell 的 `powershell.exe` |
| WSL | WSLg 下可用 `wl-clipboard`，也可用 `win32yank.exe` | 读取 Windows 宿主剪贴板，要求开启互操作并能找到 `powershell.exe`，不会回退到 WSLg |

- `Space mi` 在支持 Kitty 图形协议的终端中预览本地图片。非 PNG 格式建议装 ImageMagick，Windows 请确认 `magick` 可用，系统自带的 `convert.exe` 不是图片转换器。终端不支持预览时交给系统默认应用。
- 截图只写入文档旁的普通 `assets/` 目录。若 `assets` 是符号链接，粘贴会停止。
- Windows 也请用 `assets/shot.png` 这样的相对链接。补全不处理盘符路径。

## 常用操作

空启动时，首页的 Recent Files 先列出当前目录下最近打开的 5 个文件，其他项目按最近访问时间排序，每组最多 3 个。独立 Git 仓库各自成组，其他文件按所在目录分组。按 `1`–`9` 直接打开，窗口较小时自动减少条目。`Space fO` 搜索完整历史，`q` 退出 Neovim。

`Space` 是前缀键。`Space ff` 表示依次按空格、`f`、`f`。按下组合键的前缀后停顿约 300 ms 可看到 which-key 提示。`Space fk` 搜索当前可用的各模式映射，回车关闭列表。以下默认是普通模式。

| 按键 | 操作 |
| --- | --- |
| `j` / `k` | 按屏幕行移动。`gj` / `gk` 和 `5j` / `5k` 按实际行移动，`dj` 等操作保持原义 |
| `Tab` / `Shift-Tab` | 下一个、上一个缓冲区。终端能区分 `Ctrl-i` 和 `Tab` 时，`Ctrl-i` 仍可向前跳转 |
| `Space k` / `Ctrl-^` | 切回当前窗口上一个缓冲区，连续按可在两个缓冲区间来回切换 |
| 选中后 `Tab` / `Shift-Tab` | 增加 / 减少缩进，保留选区 |
| `Ctrl-h/j/k/l` | 切换分屏；在 Herdr 内到达边界时，尝试切到相邻面板 |
| `Ctrl-s` / `Space c` | 有改动才保存 / 关闭缓冲区并保留分屏 |
| `Space bc` / `Space bC` | 关闭其他文件 / 关闭全部文件并留下空白页。保留分屏和侧栏，未保存的修改逐个确认 |
| `Space bh` | 关闭没有在任何窗口显示的文件，保留其他标签页中打开的文件 |
| `Space br` | 在原目录重命名当前文件。语言服务支持时同步更新引用，引用修改需手动保存 |
| `Space q` 或 `Ctrl-q` / `Space Q` | 关闭当前窗口 / 退出全部窗口。未保存时先确认 |
| `Space bd` | 对比左侧磁盘快照和右侧编辑内容。在快照里按 `q` 或 `Space c` 退出对比 |
| `Space yy` / `Space p` | 复制整行到系统剪贴板 / 从系统剪贴板粘贴。可视模式用 `Space y` 复制选区 |
| `Space Space u` | 打开或关闭撤销树，`j` / `k` 浏览版本 |
| `Space uw` / `Space us` | 切换当前窗口的自动折行 / 拼写检查。默认检查英文、忽略中日韩文字，保留文件自定义的拼写语言 |
| `Space ua` | 全局开关自动配对，保留 Markdown 列表续写和补全回车行为 |
| `Space uh` / `Space uH` | 切换普通行内提示的范围（当前行 / 全文） / 全局开关所有行内提示 |
| `Space e` / `Space o` | 开关文件树 / 在树与编辑窗口间切换。树内 `h`、`l` 收展或打开，`[b`、`]b` 切换视图，`Y` 复制路径 |
| `Space f` `Enter` | 继续上次搜索，保留筛选内容、选中项和列表位置 |
| `Space ff` / `Space fF` | 按文件名搜索 / 包含隐藏和忽略的文件，仍排除 `.git` |
| `Space fw` / `Space fc` / `Space ft` | 搜索正文、光标下的词、TODO 和 FIXME 等注释 |
| `Space fW` / `Space fl` | 包含隐藏和忽略文件的全文搜索（排除 `.git`） / 搜索当前缓冲区的行 |
| `Space fo` / `Space fO` | 当前工作目录（含子目录） / 全局最近文件 |
| `Space fb` / `Space fr` / `Space fn` | 缓冲区、寄存器、通知历史 |
| `Space fC` / `Space fh` / `Space f;` | 搜索命令、帮助、全部 Snacks Picker |
| `Space ss` / `Space sg` | 当前文件 / 项目替换。可视模式用选区预填；`Space se` / `Space sw` 用光标词预填 |
| 选中后 `Space sv` | 在两个输入框中依次填写查找原文（区分大小写）和替换文本，留空替换框可删除。只匹配完全落在原选区内的单行文本，矩形选区跳过仅覆盖一部分的宽字符和 Tab。输入时 `Esc` 取消，确认时 `y` 替换、`n` 跳过、`a` 全部替换、`q` 停止、`l` 替换当前项后停止。一次 `u` 撤销整批修改 |
| `Space fs` / `Space fS` | 当前文件 / 工作区符号；在 Markdown 中搜索标题 |
| `Space fd` / `Space fD` | 当前文件 / 当前工作目录已有的诊断 |
| `Space tl` / `Space tm` | 打开 Lazy 插件管理 / Mason 语言工具管理 |
| `Space tw` / `Space td` / `Space tb` | 开关 Yazi、Lazydocker、bottom 浮动终端 |

复制和粘贴会短暂标蓝、标绿；撤销和重做标紫，`.` 重复、大小写转换及 `Ctrl-a` / `Ctrl-x` 标黄。
后两类操作如果只删除了文字，行尾会闪一下 `−`。`n` / `N` / `*` / `#` 跳转后，命中行末短暂显示匹配序号。
无改动时按 `Ctrl-s`、停止录制宏、设置书签和更新 Git 暂存区时，右下角会简短确认，不写入通知历史。

`Space br` 仅改名时保留原文件字节。使用系统的原子改名接口，目标已存在时不会覆盖。
需要 LuaJIT 和相应的系统、文件系统支持；缺少支持时会停止并提示原因。
如果磁盘内容已在外部改变，选择保留编辑后即使撤销到未修改状态，也需先解决冲突。
可用 `Space bd` 对比，再用 `:write` 保存当前内容，或用 `:edit!` 放弃编辑并重新读取磁盘。

### 语法跳转和文本对象

只绑定当前语言支持的 Tree-sitter 对象。小写跳到开头，大写跳到结尾，`]` 向后找，`[` 向前找。跳转支持普通模式、可视模式和操作符等待模式。

| 对象 | 下一个 / 上一个 | 内部 / 整体 | 和下一个 / 上一个交换 |
| --- | --- | --- | --- |
| 函数 | `]f` / `[f` | `if` / `af` | `>F` / `<F` |
| 代码块 | `]k` / `[k` | `ik` / `ak` | `>K` / `<K` |
| 参数 | `]a` / `[a` | `ia` / `aa` | `>A` / `<A` |
| 类 | — | `ic` / `ac` | — |
| 循环 | — | `io` / `ao` | — |
| 条件语句 | — | `i?` / `a?` | — |

例如 `dif` 删除函数体，`vaf` 选中整个函数，`cia` 修改参数。支持参数跳转时，`]a` / `[a` 等会覆盖原生参数列表导航。Markdown 保留 `ic` / `ac` 选择代码块，`]b` / `[b` 仍切换缓冲区。

### 主题

固定使用官方 Catppuccin Mocha，终端切换到浅色外观时仍保持深色。

### Markdown

阅读时渲染全文，插入模式只展开当前块的源码。`Space um` 切换所有 Markdown 文档的渲染。输入本地链接时用 `/` 进入目录、`#` 补全标题。

标题锚点保留标点两侧的空格，例如 `A & B` 对应 `#a--b`，`A B` 对应 `#a-b`。
按 `Space f Enter` 恢复标题搜索时，会重新读取原文档，优先使用未保存的内容。
用 `:saveas` 另存后仍搜索原文件，用 `Space br` 改名后则跟随新路径。

| 按键 | 操作 |
| --- | --- |
| `Enter` / `o` | 普通模式回车跟随链接；插入模式行尾回车或普通模式 `o` 续写列表和引用，空项退出 |
| `Ctrl-a` / `Ctrl-x` | 光标在任务框上时切换勾选状态，也可增减数字 |
| `Space mt` / `Space mT` | 找本文 / 项目里的未完成任务 |
| `Space mb` / `Space mB` / `Space mc` | 查文档反链、章节反链、检查本地链接 |
| `Space mh` / `Space ml` / `Space mj` / `Space mk` | 整节提升、降级、下移、上移 |
| `ih` / `ah`、`ic` / `ac` | 章节或代码块文本对象。例如 `vih` 选章节正文，`vac` 连代码围栏一起选 |
| `Space mp` / `Space mi` | 粘贴截图到文档旁的 `assets/` 并插入链接 / 预览本地图片 |
| `Space mu` | 预览文档旁 `assets/` 中未找到 Markdown 引用的图片 |
| `Space mw` | 字数与阅读时间 |
| 选中后 `Space mb` / `mi` / `ms` / `mc` / `ml` | 依次为粗体、斜体、删除线、行内代码、用剪贴板网址创建链接。每组都以空格开头 |

项目扫描从 Git 根目录开始，仓库外从当前文档目录开始。已保存的文件遵守忽略规则，
即使已打开也一样。扫描会读取未保存的编辑。`Space mu` 只提供预览，不会删除图片。

### 代码与 Git

- 诊断：`gl` 或原生 `Ctrl-w d` 浮窗查看当前行全部诊断。`[d` / `]d` 跳到上一条 / 下一条，换成 `e` 只跳错误，`w` 只跳警告。支持次数前缀。
- `Space ud` 全局开关诊断显示，`Space uv` / `Space uV` 分别切换行尾摘要 / 当前行下方的详情。
- `Space lc` 重启当前缓冲区连接的语言服务，`Space li` 查看 LSP 状态。
- 补全：插入模式用 `Ctrl-n` / `Ctrl-p` 选择候选，`Ctrl-y` 确认，未选时接受首项；回车取消候选并换行。`Tab` / `Shift-Tab` 跳转片段占位符。
- 导航：语言服务支持时，`gd` / `gD` 跳到定义 / 声明，`grr` / `gri` / `grt` 查引用、实现和类型定义，`[[` / `]]` 在当前文件的引用间移动。
- 编辑：`Space lr` 重命名符号，`Space la` / `Space lA` 查看当前位置 / 文件级代码操作。
- Git：`[g` / `]g` 在正文跳改动块，在文件树跳改动文件。`vig` 选中当前改动块，`yig` 复制它。`Space gp` 预览当前块，`Space gd` 与暂存区对比，`Space gb` 看当前行归属。
- `Space gs` 暂存或取消暂存，`Space gr` 还原改动块，选中后可按行处理。`Space gR` 确认后还原整个缓冲区的未暂存改动，不自动写盘。
- `Space gg` / `Space gf` / `Space gl` 打开 Lazygit、文件历史、仓库历史。`Space go` 在浏览器打开代码，`Space gy` 复制固定到提交的链接。

## 语言工具

首次打开有预设的文件时，按项目配置选工具，缺少的才请求 Mason 安装。已安装的工具不会改变选择顺序。项目内的 Node 命令查找到当前 Git 仓库根目录为止，可在子项目间共享。打开不熟悉的项目时留意：语言服务和格式化器可能运行项目提供的程序。

- `:lua vim.print(vim.b.language_tools)` 查看当前文件的预设结果。实际连接的服务用 `:checkhealth vim.lsp` 查看。
- `Space lf` 或 `:Format` 手动格式化，保存时不会触发。右下角显示工具名、是否有改动或失败原因。每次只使用一个格式化器；未指定外部工具且未禁用时，可使用语言服务的格式化能力。
- `:Mason` 浏览、安装或更新工具，`:LspInstall` 选择语言服务。自动安装失败时看 `:MasonLog`，修好依赖后在 `:Mason` 重试。语法解析器独立管理，查看 `:TSLog`。
- `Space mc` 会等待 rumdl 安装完成，再检查 Markdown 链接。安装失败后可再次按键重试。
- 文件达到 10,000 行或 256 KiB 时跳过 Tree-sitter 高亮和自动配对。Markdown 保留普通缩进线，关闭当前作用域高亮；括号只做同行配对，检查嵌入语言时只解析光标附近的行。

| 文件或项目 | 选择规则 |
| --- | --- |
| Markdown | 默认 rumdl。最近的配置优先，同目录按 rumdl、mdformat、Prettier 排序。手动查链接仍用 rumdl |
| Lua | LuaLS 提供语言服务，StyLua 格式化 |
| Python | 默认 ty 做类型分析，Ruff 检查和格式化。识别 BasedPyright、Pyrefly、Pyright 和 Black 的项目配置 |
| JS、TS、JSX、TSX | 从锁文件目录（没有则用仓库根目录）向上查找 TypeScript 7+，再查 PATH。默认 Prettier，检查按项目选 Biome、Oxlint 或 ESLint。仅有 `deno.lock` 也能识别 Deno 项目 |
| Vue、Svelte、Astro | 识别框架依赖或配置后才启动对应服务。Vue 额外用 vtsls 支持脚本；识别到 Tailwind 时再加载对应服务 |
| HTML、CSS、SCSS、Less、GraphQL | HTML 和样式文件有对应语言服务；GraphQL 只按项目选 Web 工具。SCSS、Less 不交给 Biome |
| JSON、JSONC、YAML | jsonls / yamlls 提供结构补全和校验。JSON 按 Web 配置选格式化器，YAML 仅在项目指定 Prettier 时格式化 |
| Shell、TOML | `sh` / `bash` 使用 bashls、ShellCheck、shfmt。TOML 默认 Tombi，有 Taplo 配置时可沿用 Taplo |
| Dockerfile、Compose | 分别使用 Dockerfile 和 Compose 服务；Compose 沿用 YAML 格式化规则 |
| Rust、Go、C/C++ | 识别到项目标记才启动 rust-analyzer、gopls 或 clangd。Rust 和 Go 还需系统提供 `cargo` 和 `go` |
| Nix | 由 Nix 环境提供 `nixd` |

同一工作区的同名 Node 语言服务共用一个进程，从工作区根目录向上找命令。子包若共用工作区，只装在子包内的语言服务器不会被选中。格式化器仍从当前文件所在目录向上查找。

TypeScript 优先读取命令实际指向的包版本，无法确认时在后台运行 `--version`。探测超时会继续尝试其他候选；若仍无法确认版本，会提示原因并跳过本次自动安装。

**Prettier 和 Biome**：离文件更近的配置优先，同目录优先 Biome。若 Biome 关闭了格式化且有 Prettier 配置，则由 Prettier 格式化，Biome 仍可负责检查。

完整规则见 [presets.lua](lua/languages/presets.lua)，工具包名与前置条件见 [servers.lua](lua/languages/servers.lua)。

### 依赖版本检查

安装 `deps-lsp` 后，打开 `package.json`、`pnpm-workspace.yaml`、
`Cargo.toml`、`pyproject.toml` 等[依赖清单](lua/languages/dependencies.lua)
时会自动向包仓库查询版本。**私有包名也可能发往公共仓库。**
如需避免查询，在打开清单前按 `Space up`。以下开关对整个会话生效，重启后恢复默认。

| 快捷键 | 默认 | 功能 |
| --- | --- | --- |
| `Space up` | 开 | 启停 deps-lsp，保留下面两项的设置，不影响其他语言服务 |
| `Space uo` | 关 | 向 OSV.dev 查询已知漏洞，在诊断和悬浮文档中显示 |
| `Space uS` | 关 | 按 `K` 时向 deps.dev 查询 OpenSSF 评分和构建来源（若有） |

- `↑` 表示候选版本在声明范围内，`↗` 表示超出范围，`·` 表示无法判断。
  只标注服务返回的候选版本，不另查范围内的最高版本，也不限制更新菜单。
  支持 npm、pnpm 和 Cargo 常用范围，以及 Python 的 `==1.2.3`。
  `catalog:` 引用在 `pnpm-workspace.yaml` 中看声明。
  Cargo 中 Tombi 的 `→ "1.4.0"` 表示锁定版本。
- 依赖更新显示整份清单，不受 `Space uh` 影响。`Space uH` 可隐藏所有行内提示，
  隐藏提示仍会查询。
- 光标放在依赖上按 `K` 查看版本信息，`gl` 查看诊断，`Space la` 选择版本。
  检查不会改写清单或锁文件。确认修改并保存后，用项目的包管理器同步锁文件。

## 配置入口

从 [init.lua](init.lua) 查看加载顺序。大多数按键与对应功能放在一起，使用 [map](lua/lib/map.lua) 同时定义动作和说明。which-key 和快捷键搜索会读取这些说明。

| 位置 | 职责 |
| --- | --- |
| [lua/config](lua/config) | 基础选项、通用按键、缓冲区、磁盘对比、[环境自检](lua/config/health.lua) |
| [lua/lib](lua/lib) | 共用的按键注册、选区处理、颜色计算和大文件判断 |
| [lua/ui](lua/ui) | 配色、状态栏、文件标签、命令行、通知和按键提示 |
| [lua/plugins](lua/plugins) | 文件树、搜索、Git、自动配对等插件的加载和按键 |
| [lua/integrations](lua/integrations) | Herdr 导航、外部终端工具和 Git 网页链接 |
| [lua/languages](lua/languages) | 语言预设、安装、补全、诊断、格式化和 Markdown 操作 |
| [after/ftplugin/markdown.lua](after/ftplugin/markdown.lua) | Markdown 局部映射和文件类型切换时的清理 |
| [queries/markdown](queries/markdown) 与 [after/queries/markdown](after/queries/markdown) | 标题、折叠与高亮规则 |

修改 Lua 配置后可在仓库根目录运行 `stylua --check --verify init.lua lua after tests`。若 StyLua 只由 Mason 安装，它所在的目录未必在外部终端的 `PATH` 中。

### 回归测试

在仓库根目录运行。两项检查使用临时文件和本地模拟语言服务。

```sh
nvim -u NONE -i NONE -n --headless -l tests/rename.lua
nvim -u NONE -i NONE -n --headless -l tests/lsp.lua
```

- `rename.lua`：改名时保留原文件字节，遇到外部修改或回滚时不覆盖已有文件。
- `lsp.lua`：升级 Neovim 后检查重连时的编辑同步，以及改名后保存、重载时使用的文件路径。
  针对 0.13.0 的兼容处理集中在 [documents.lua](lua/languages/documents.lua)。
