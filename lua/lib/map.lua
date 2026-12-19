-- 通用快捷键写法：沿用 vim.keymap.set 的前三个参数，最后直接传入说明。

---@param mode string|string[]
---@param lhs string
---@param rhs string|function
---@param desc string
return function(mode, lhs, rhs, desc)
  vim.keymap.set(mode, lhs, rhs, { desc = desc })
end
