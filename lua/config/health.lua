-- :checkhealth config 按需运行。只检查当前环境，不启动插件、安装工具或修改 PATH。
local health = vim.health
local fn = vim.fn

-- 即使首次启动在安装插件时中断，仍可用 -u NONE 运行这项检查。
local function startup()
  health.start "Neovim and plugins"
  health.info("Config: " .. fn.stdpath "config")
  health.info("Data: " .. fn.stdpath "data")
  local version = "Neovim " .. tostring(vim.version())
  if fn.has "nvim-0.13" == 1 then
    health.ok(version)
  else
    health.error(version, "Install Neovim 0.13 or later for UI2 and native completion.")
  end
  local git = fn.exepath "git"
  if git == "" then
    health.error("Git is required to install plugins.", "Install Git and add git to PATH.")
  else
    health.ok("Git: " .. git)
  end
  if fn.filereadable(vim.fs.joinpath(fn.stdpath "config", "lazy-lock.json")) == 0 then
    health.warn("Missing lazy-lock.json", "Restore lazy-lock.json from the same config revision.")
  end
end

-- 可选工具缺失时标出受影响的操作，不把未使用的功能报成错误。
local function optional(cmd, feature, advice)
  if fn.executable(cmd) == 1 then
    health.ok(feature .. ": " .. cmd)
  else
    health.info(feature .. ": " .. cmd .. " not found. " .. advice)
  end
end

-- 只运行版本查询，限制等待时间。旧版命令即使在 PATH 中也可能无法完成操作。
local function version(path, minimum, advice)
  local ok, result = pcall(
    function() return vim.system({ path, "--version" }, { text = true }):wait(1500) end
  )
  -- rg 的后续行包含编译选项，只解析首行。
  local line = ok and result.code == 0 and (result.stdout or ""):match "^[^\r\n]+"
  local found = line and vim.version.parse(line)
  if not found then
    health.warn("Could not verify " .. path .. " >= " .. minimum, advice)
  elseif vim.version.lt(found, minimum) then
    health.warn(("%s is %s; need >= %s"):format(path, found, minimum), advice)
  else
    health.ok(("%s (%s)"):format(path, found))
  end
end

local function any(names)
  for _, name in ipairs(names) do
    if fn.executable(name) == 1 then return name end
  end
end

-- 缺少解析器时才会编译。Mason 尚未初始化时，其 bin 目录可能还不在 PATH 中。
local function parsers()
  health.start "Tree-sitter parser installation"
  local cli = fn.exepath "tree-sitter"
  if cli == "" then
    cli = fn.exepath(vim.fs.joinpath(fn.stdpath "data", "mason/bin/tree-sitter"))
  end
  if cli == "" then
    health.info "Tree-sitter CLI will be requested from Mason when needed (:MasonInstall tree-sitter-cli)."
  else
    version(cli, "0.26.1", "Update tree-sitter-cli through Mason or your system package manager.")
  end
  for _, cmd in ipairs { "curl", "tar" } do
    if fn.executable(cmd) == 0 then
      health.warn("Parser installation needs " .. cmd, "Install " .. cmd .. " and add it to PATH.")
    end
  end
  local cc = any { "cc", "gcc", "clang", "cl", "clang-cl", vim.env.CC }
  if cc then
    health.ok("C compiler detected: " .. cc)
  else
    health.warn("No C compiler found for new parsers.", "Install Clang, GCC or MSVC build tools.")
  end
end

-- 语言工具按文件和项目选择。这里只检查安装前提，不要求预装所有语言服务。
local function languages()
  health.start "Language tools (on demand)"
  if fn.has "win32" == 1 then
    if not any { "pwsh", "powershell" } then health.warn "Install PowerShell for Mason." end
    if not any { "7z", "peazip", "arc", "wzunzip", "winrar" } then
      health.info "Install 7-Zip (7z) for Mason archives."
    end
  else
    for _, cmd in ipairs { "unzip", "gzip" } do
      optional(cmd, "Mason archives", "Install " .. cmd .. " with your package manager.")
    end
  end
  if fn.executable "node" == 0 or fn.executable "npm" == 0 then
    health.info "Install Node.js and npm for Web tools, JSON/YAML servers and bashls."
  end
  if not any { "python3", "python" } then
    health.info "Install Python 3 with venv and pip for ty, Black and mdformat."
  end
  optional("cargo", "Rust projects", "Install the Rust toolchain.")
  optional("go", "Go projects", "Install Go for gopls.")
  optional("deps-lsp", "Dependency versions", "Install deps-lsp from GitHub Releases or Cargo.")
  health.info "Browse tools with :Mason. See :MasonLog for installation errors."
end

-- 图片粘贴与普通文本使用不同的剪贴板接口；只检查读取工具，不请求截图。
local function clipboard()
  health.start "Clipboard and Markdown images"
  if
    fn.has "mac" == 1
    and not vim.g.clipboard
    and (fn.executable "pbcopy" == 0 or fn.executable "pbpaste" == 0)
  then
    health.info "Text clipboard needs pbcopy and pbpaste. Check /usr/bin in PATH."
  elseif fn.has "clipboard" == 1 then
    health.ok "Text clipboard provider detected (Space y / Space p)"
  else
    health.info "No text clipboard provider. See :help clipboard and :checkhealth vim.provider."
  end

  local paste = "Paste screenshot (Space mp)"
  if fn.has "mac" == 1 then
    optional("osascript", paste, "Check /usr/bin in PATH.")
  elseif fn.has "win32" == 1 or fn.has "wsl" == 1 then
    optional("powershell.exe", paste, "Use Windows PowerShell. In WSL, enable Windows interop.")
  elseif vim.env.WAYLAND_DISPLAY then
    optional("wl-paste", paste, "Install wl-clipboard.")
  elseif vim.env.DISPLAY then
    optional("xclip", paste, "Install xclip for X11.")
  else
    health.info "Space mp needs a Wayland or X11 session on Linux."
  end

  -- Windows 自带的 convert.exe 不是 ImageMagick。
  if fn.executable "magick" == 0 and (fn.has "win32" == 1 or fn.executable "convert" == 0) then
    health.info "Install ImageMagick for non-PNG previews (Space mi) in a graphics terminal."
  end
end

-- 外部终端工具只在按键时启动。Herdr 外仅使用 Neovim 的窗口导航。
local function terminals()
  health.start "Optional terminal tools"
  optional("lazygit", "Git UI (Space gg)", "Install lazygit.")
  optional("yazi", "File manager (Space tw / Space tW)", "Install yazi.")
  optional("lazydocker", "Containers (Space td)", "Install lazydocker and configure Docker.")
  optional("btm", "System monitor (Space tb)", "Install bottom.")
  if vim.env.HERDR_PANE_ID and vim.env.HERDR_PANE_ID ~= "" then
    local bin = vim.env.HERDR_BIN_PATH
    optional(bin and bin ~= "" and bin or "herdr", "Herdr panes", "Check HERDR_BIN_PATH.")
  end
end

-- 由 Neovim 发现此模块，启动时不注册命令或加载插件。
local function check()
  startup()
  health.start "Project search"
  local rg = fn.exepath "rg"
  if rg == "" then
    health.warn(
      "Missing rg: text search, TODOs, project replace and Markdown scans are unavailable.",
      "Install ripgrep 14 or later and add rg to PATH."
    )
  else
    version(rg, "14.0.0", "Update ripgrep for project replace.")
  end
  parsers()
  languages()
  clipboard()
  terminals()
end

return { check = check }
