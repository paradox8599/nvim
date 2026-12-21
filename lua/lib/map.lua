-- 通用快捷键写法：沿用 vim.keymap.set 的前三个参数，接着传说明和可选的缓冲区编号。

---@param mode string|string[]
---@param lhs string
---@param rhs string|function
---@param desc string
---@param buffer? integer
return function(mode, lhs, rhs, desc, buffer)
  vim.keymap.set(mode, lhs, rhs, { desc = desc, buffer = buffer })
end
