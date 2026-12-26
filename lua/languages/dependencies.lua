-- deps-lsp 由系统提供。仅在依赖清单中联网查版本，不接管普通 JSON、TOML 或 YAML。
if vim.fn.executable "deps-lsp" == 0 then return end
local map = require "lib.map"
local start = require "languages.start"
local api = vim.api

local manifests = {}
for _, name in ipairs {
  "package.json",
  "pnpm-workspace.yaml",
  ".yarnrc.yml",
  "deno.json",
  "deno.jsonc",
  "Cargo.toml",
  "go.mod",
  "pyproject.toml",
  "Pipfile",
  "requirements.txt",
  "constraints.txt",
  "Gemfile",
  "pubspec.yaml",
  "composer.json",
  "Package.swift",
  "pom.xml",
  "build.gradle",
  "build.gradle.kts",
  "libs.versions.toml",
  "Directory.Packages.props",
  "packages.config",
} do
  manifests[name] = true
end

local function root_dir(buf)
  if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" then return end
  local path = api.nvim_buf_get_name(buf)
  local name = vim.fs.basename(path)
  if not manifests[name] and not name:match "%.[cf]sproj$" and not name:match "%.vbproj$" then
    return
  end
  if path:find "://" then return end
  local root =
    vim.fs.root(buf, { ".git", "pnpm-workspace.yaml", "Cargo.lock", "go.work", "uv.lock" })
  return root or vim.fs.dirname(path)
end

-- 服务会在“已是最新”的标记后附加版本号，即使标记为空也会显示。
local function update(buf, line, col, text)
  local version = text:match "^↑ (.+)$"
  if not version then return end
  local file = vim.fs.basename(api.nvim_buf_get_name(buf))
  local satisfies = require "languages.dependency_range"
  local allowed = satisfies(file, line:sub(1, col), version)
  -- 把提示移到闭引号和逗号之后，避免看起来像版本字符串的一部分。
  local suffix = line:sub(col + 1):match [[^["'],?]]
  if suffix then col = col + #suffix end
  if allowed == nil then return "· " .. version, "LspInlayHint", col end
  if allowed then return text, "DiagnosticSignHint", col end
  return "↗ " .. version, "Comment", col
end

-- 版本提示始终按全文请求，跟随全局开关和文档同步，不跟随光标或 uh。
local hints = require "languages.hints"
local ns = api.nvim_create_namespace "full_hints:deps_lsp"
local pending = {}

local function refresh(client, buf)
  local id = pending[buf]
  if id and client.requests[id] then client:cancel_request(id) end
  pending[buf] = nil
  if not api.nvim_buf_is_loaded(buf) then return end
  if not hints.enabled then
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    return
  end

  local ok, request_id = client:request("textDocument/inlayHint", {
    textDocument = vim.lsp.util.make_text_document_params(buf),
    range = vim.range(buf, 0, 0, api.nvim_buf_line_count(buf), 0):to_lsp(client.offset_encoding),
  }, function(err, result, ctx)
    if pending[buf] ~= ctx.request_id then return end
    pending[buf] = nil
    if err or not hints.enabled or not client.attached_buffers[buf] then return end
    if ctx.version ~= vim.lsp.util.buf_versions[buf] then return end
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for _, hint in ipairs(result or {}) do
      hints.render(buf, ns, client, hint, update)
    end
  end, buf)
  if ok then pending[buf] = request_id end
end

api.nvim_create_autocmd({ "LspNotify", "LspDetach" }, {
  callback = function(event)
    local action = event.data.method
    if
      event.event == "LspNotify"
      and action ~= "textDocument/didOpen"
      and action ~= "textDocument/didChange"
    then
      return
    end
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if not client or client.name ~= "deps_lsp" then return end
    if event.event == "LspDetach" then
      pending[event.buf] = nil
      api.nvim_buf_clear_namespace(event.buf, ns, 0, -1)
    elseif hints.enabled then
      refresh(client, event.buf)
    end
  end,
})

local function refresh_all(client)
  for buf in pairs(client.attached_buffers) do
    refresh(client, buf)
  end
end

function hints.on_toggle()
  for _, client in ipairs(vim.lsp.get_clients { name = "deps_lsp" }) do
    refresh_all(client)
  end
end

-- 普通更新只显示行内提示，gl 和诊断列表仍能查看详情。其余诊断沿用全局样式和开关。
local function on_init(client)
  -- :lsp restart 会另行排队，按旧缓冲区列表重新附着。在首次 didOpen 前剔除
  -- 已关闭或改名的文档；此时还没有建立同步状态，也无需发送 didClose。
  local enabled = vim.lsp.is_enabled "deps_lsp"
  for buf in pairs(client.attached_buffers) do
    if not enabled or root_dir(buf) ~= client.root_dir then client.attached_buffers[buf] = nil end
  end
  if not enabled then return client:stop() end
  -- 版本提示始终按全文请求，避免普通提示再按光标位置重复请求。
  client.server_capabilities.inlayHintProvider = nil
  -- v8 同时推送和响应诊断请求。只用推送，避免查询结果到达前留下 Unknown package。
  client.server_capabilities.diagnosticProvider = nil
  local opts = {}
  for _, key in ipairs { "virtual_text", "virtual_lines", "signs", "underline" } do
    opts[key] = function()
      local style = vim.diagnostic.config()[key]
      if not style then return false end
      return vim.tbl_extend("force", style == true and {} or style, {
        severity = { min = vim.diagnostic.severity.INFO },
      })
    end
  end
  vim.diagnostic.config(opts, vim.lsp.diagnostic.get_namespace(client.id))
end

local options = {
  cold_start = { enabled = false },
  loading_indicator = { enabled = false },
  code_lens = { enabled = false },
  diagnostics = { vulnerabilities_enabled = false },
  supply_chain = { enabled = false },
  inlay_hints = { needs_update_text = "↑ {}" },
}

vim.lsp.config("deps_lsp", {
  cmd = { "deps-lsp", "--stdio" },
  cmd_env = { RUST_LOG = "warn" },
  root_dir = function(buf)
    local root = root_dir(buf)
    if root then start(buf, "deps_lsp", root) end
  end,
  -- 切换漏洞检查后也由服务重新推送诊断。
  capabilities = { workspace = { diagnostics = { refreshSupport = false } } },
  before_init = function(params) params.initializationOptions = options end,
  handlers = {
    ["workspace/inlayHint/refresh"] = function(err, _, ctx)
      local client = vim.lsp.get_client_by_id(ctx.client_id)
      if not err and hints.enabled and client then refresh_all(client) end
      return vim.NIL
    end,
  },
  on_init = on_init,
})
vim.lsp.enable "deps_lsp"

-- 总开关只停止 deps-lsp，保留其他语言服务及两项安全查询的会话偏好。
map("n", "<leader>up", function()
  local enabled = not vim.lsp.is_enabled "deps_lsp"
  if not enabled then
    -- 退出握手期间旧客户端仍在列表里，先解除附着，避免快速重开时再次收到文档。
    for _, client in ipairs(vim.lsp.get_clients { name = "deps_lsp", _uninitialized = true }) do
      for buf in pairs(client.attached_buffers) do
        vim.lsp.buf_detach_client(buf, client.id)
      end
    end
  end
  vim.lsp.enable("deps_lsp", enabled)
  vim.notify("Dependency checks: " .. (enabled and "on" or "off"))
end, "Toggle dependency checks")

local function toggle(key, label, section, field)
  map("n", "<leader>u" .. key, function()
    section[field] = not section[field]
    local status = section[field] and "on" or "off"
    if vim.lsp.is_enabled "deps_lsp" then
      for _, client in ipairs(vim.lsp.get_clients { name = "deps_lsp", _uninitialized = true }) do
        -- 初始化中的客户端会在握手完成后自动发送 settings。
        client.settings = options
        if client.initialized then
          client:notify("workspace/didChangeConfiguration", { settings = options })
        end
      end
    else
      status = status .. " (dependency checks off)"
    end
    vim.notify(label .. ": " .. status)
  end, "Toggle " .. label)
end
toggle("o", "OSV vulnerability checks", options.diagnostics, "vulnerabilities_enabled")
toggle("S", "Supply chain details", options.supply_chain, "enabled")
