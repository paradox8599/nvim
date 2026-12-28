# 配置维护

[返回 README](../README.md) · [环境与排查](setup.md)

## 插件版本

**同步配置只需拉取仓库并重启 Neovim。** `:Lazy sync` 还会升级插件。

启动时按 [lazy-lock.json](../lazy-lock.json) 安装和恢复插件，包括 lazy.nvim 自身。
版本一致时不检查远程更新，启动同步不会改写锁文件。
插件存放在 `stdpath('data')/lazy-native`，与旧 AstroNvim 的 `lazy` 目录分开。

| 目的 | 操作 |
| --- | --- |
| 检查更新 | `Space tl` 打开 Lazy，按 `C` |
| 主动升级 | 在插件上按 `u`，或用 `U` 更新全部。验证后将锁文件随配置一起提交 |
| 新增插件 | 修改 [plugins.lua](../lua/config/plugins.lua)，重启后按未锁定提示运行 `:Lazy install`，再重启 |
| 移除插件 | 删除声明，重启后用 `:Lazy clean` 清理 |

Mason 工具和 Tree-sitter 解析器独立管理。需要排查安装问题时，见[环境自检](setup.md#环境自检)。

## 修改配置

从 [init.lua](../init.lua) 查看加载顺序。按键与对应功能放在一起。
用 [map](../lua/lib/map.lua) 定义动作和说明，which-key 和 `Space fk` 共用这些说明。

```text
lua/
├── config/        基础选项、通用按键、缓冲区、插件管理与环境自检
├── integrations/  外部终端工具、Herdr 导航和 Git 网页链接
├── languages/     语言预设、补全、诊断、格式化与 Markdown 编辑
├── lib/           按键注册、选区处理、颜色计算和大文件判断
├── plugins/       文件树、搜索、Git 等插件配置与局部按键
└── ui/            主题、状态栏、文件标签、命令行、通知与操作反馈
```

- **语言工具**：在 [presets.lua](../lua/languages/presets.lua) 查看项目识别和选择顺序，
  在 [servers.lua](../lua/languages/servers.lua) 查工具包名与安装条件。
- **Markdown**：[局部按键](../after/ftplugin/markdown.lua)随文件类型生效。
  语法规则见 [queries/markdown](../queries/markdown) 和 [after/queries/markdown](../after/queries/markdown)。
- **插件启动**：[lazy.lua](../lua/config/lazy.lua) 负责引导和版本同步。修改启动逻辑后，确认插件已就绪时重启不会改动锁文件。

## 检查改动

在仓库根目录运行。两项回归测试使用临时文件和本地模拟语言服务。

```sh
stylua --check --verify init.lua lua after tests yazi
nvim -u NONE -i NONE -n --headless -l tests/rename.lua
nvim -u NONE -i NONE -n --headless -l tests/lsp.lua
```

如果 StyLua 由 Mason 安装，可在 Neovim 中用 `:echo exepath('stylua')` 查看路径。

- [rename.lua](../tests/rename.lua) 检查改名时保留原文件字节，以及外部修改与回滚时的覆盖保护。
- [lsp.lua](../tests/lsp.lua) 检查重连时的编辑同步、改名后保存和重载的路径。
  升级 Neovim 时也请复核 [documents.lua](../lua/languages/documents.lua) 中针对 0.13.0 的兼容处理。

已安装 Snacks、Yazi 和 ImageMagick 时，可额外检查图片切换、浮窗复用和退出清理：

```sh
nvim -u NONE -i NONE -n --headless -l tests/yazi.lua
```

[图片测试](../tests/yazi.lua)使用真实的 Yazi 和模拟的图形终端。
已验证 Yazi 26.9.1 和 Neovim 0.13.0。升级后也请在终端按 `Space tw`，
检查缩放窗口和打开 `Tab` 信息框时的图片位置。
