-- 通用快捷键写法：沿用 vim.keymap.set 的前三个参数，接着传说明和可选的缓冲区编号或映射选项。

---@param mode string|string[]
---@param lhs string
---@param rhs string|function
---@param desc string
---@param opts? integer|vim.keymap.set.Opts
return function(mode, lhs, rhs, desc, opts)
  local options = { desc = desc }
  if type(opts) == "number" then
    options.buf = opts
  elseif type(opts) == "table" then
    options = vim.tbl_extend("force", opts, options)
  end
  vim.keymap.set(mode, lhs, rhs, options)
end
