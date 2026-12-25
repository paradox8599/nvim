-- 原生诊断：跳转、全局开关和两种可独立切换的显示方式。
local style = require "ui.diagnostics"
local map = require "lib.map"

-- 停留 300 毫秒后展开当前行详情。此选项也控制空闲时写入交换文件的时机。
vim.opt.updatetime = 300

local visible = { summary = true, details = true }
local function apply()
  -- 展开详情时隐藏当前行摘要，关闭详情后所有行都可以显示摘要。
  local summary = visible.details and style.other_lines or style.summary
  vim.diagnostic.config {
    signs = style.signs,
    virtual_text = visible.summary and summary or false,
    virtual_lines = visible.details and style.details or false,
  }
end
apply()

-- 总开关由 Neovim 管理，重新开启时保留原有显示偏好。
map("n", "<leader>ud", function()
  local enabled = not vim.diagnostic.is_enabled()
  vim.diagnostic.enable(enabled)
  vim.notify("Diagnostics: " .. (enabled and "on" or "off"))
end, "Toggle diagnostics globally")

local function display_toggle(key, part, label)
  map("n", "<leader>u" .. key, function()
    visible[part] = not visible[part]
    apply()
    vim.notify(label .. ": " .. (visible[part] and "on" or "off"))
  end, "Toggle " .. label:lower())
end
display_toggle("v", "summary", "Diagnostic summaries")
display_toggle("V", "details", "Diagnostic details below current line")

map("n", "gl", vim.diagnostic.open_float, "Show line diagnostics")

-- 与原生 [d / ]d 一样支持次数，只跳到对应级别的诊断。
local function jumps(key, severity, name)
  local function jump(step)
    return function() vim.diagnostic.jump { count = step * vim.v.count1, severity = severity } end
  end
  map("n", "[" .. key, jump(-1), "Previous " .. name)
  map("n", "]" .. key, jump(1), "Next " .. name)
end
jumps("e", vim.diagnostic.severity.ERROR, "error")
jumps("w", vim.diagnostic.severity.WARN, "warning")
