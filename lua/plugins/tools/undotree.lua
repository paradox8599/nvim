---@type LazySpec
return {
  "mbbill/undotree",
  keys = {
    {
      "<leader><leader>u",
      vim.cmd.UndotreeToggle,
      desc = "[U]ndo tree toggle",
    },
  },
}
