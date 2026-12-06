# AstroNvim Configuration

A personal configuration for [AstroNvim](https://github.com/AstroNvim/AstroNvim)

## Getting Started

### Before the first launch

Make sure these commands are available on `PATH` when you launch Neovim:

- **Neovim 0.12 or later** (`nvim`): required by the pinned Tree-sitter plugin.
- **Git 2.19 or later** (`git`): downloads and updates plugins. The clone commands below use SSH, so they also need `ssh` and a GitHub SSH key.
- **Rust toolchain** (`cargo` and `rustc`): builds Blink's native completion matcher from source. The [Nix dev shell](flake.nix) can provide the Rust toolchain if you use Nix.
- **A C compiler** (such as `cc`, `gcc`, or `clang`): compiles Tree-sitter parsers.
- **`curl` and `tar`**: download and unpack Tree-sitter parsers. Cord also uses `curl` to download its Discord integration.
- **Mason's platform tools**: `unzip` and `gzip` on macOS/Linux; `pwsh` or `powershell` and an archive utility such as 7-Zip on Windows.
- **Node.js and `npm`**, plus **Python 3 with `venv` and `pip`**: Mason needs them to install the configured language tools. The Python language pack also looks for a `python` executable.

On macOS/Linux the LuaSnip build uses `make` for its optional `jsregexp` component.
The Windows C# pack needs the **.NET SDK** (`dotnet`) for its language tools.

### Tools installed by Mason

Mason is configured to install the Tree-sitter CLI (`tree-sitter`, 0.26.1 or newer is required),
`stylua`, and language servers and debug adapters such as `lua-language-server`, `vtsls`,
`clangd`, and `debugpy`. You can see their installation status in `:Mason`.
On Linux ARM, the C/C++ pack expects a separately installed `clangd`.

### Install for the features you use

| Feature | Commands |
| --- | --- |
| File search | `fd` (Debian/Ubuntu package `fd-find`, executable `fdfind`) is preferred; the file picker can fall back to `rg` or `find`. |
| Text search and replace | `rg` (ripgrep). GrugFar also supports `ast-grep` if you select that engine. |
| JSON and YAML queries | `jq` and the [kislyuk Python implementation of `yq`](https://github.com/kislyuk/yq). The Go implementation of `yq` is incompatible with `nvim-jqx`. |
| Terminal shortcuts | `lazygit` (`<leader>gg`, also used for Git history), `lazydocker` (`<leader>td`, needs access to Docker), `yazi` (`<leader>tw`), `btm` from bottom (`<leader>tb`), `lazysql` (`<leader>tq`), and `opencode` (`<leader>ga`). |
| Jupyter notebooks | `jupytext` to open and save `.ipynb` files. |
| Hex editor | `xxd` for `<leader>uB`. |
| System clipboard and opening links | A clipboard provider such as `wl-copy` / `wl-paste` on Wayland or `xclip` on X11. Opening links on Linux uses `xdg-open`; macOS supplies `pbcopy`, `pbpaste`, and `open`. |
| C/C++ builds and TypeScript checks | `cmake` for CMake projects and `tsc` for `:TSC` (a project-local TypeScript installation works). |
| Rust development | `rust-analyzer` and `clippy`; `dot` from Graphviz for crate graphs. |
| Nix development | `nixfmt` for formatting. The Linux Nix pack also uses `nixd`, `statix`, and `deadnix`. |
| Markdown math and image viewing | `utftex` or `latex2text` for Markdown math, and ImageMagick (`magick`) for image conversion in Snacks. |
| Extra Snacks pickers | `gh` for GitHub issues and pull requests, `zoxide` for its directory picker, and `cliphist` for its clipboard history picker. |
| Discord from WSL | [`cord.sh`](cord.sh) uses `pidof`, `socat`, and `npiperelay.exe`. |

If you use [`.envrc`](.envrc) to load the dev shell automatically, install Nix and `direnv`.

### Make a backup of your current nvim configs

- Linux & MacOS

  ```shell
  mv ~/.config/nvim ~/.config/nvim.bak
  ```

- Windows

  ```powershell
  mv ~\AppData\Local\nvim ~\AppData\Local\nvim.bak
  ```

### Clone the repository

- Linux & MacOS

  ```shell
  git clone git@github.com:paradox8599/nvim.git ~/.config/nvim
  ```

- Windows

  ```powershell
  git clone git@github.com:paradox8599/nvim.git ~/AppData/Local/nvim
  ```
