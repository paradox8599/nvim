-- columns limit highlighter

return {
  "m4xshen/smartcolumn.nvim",

  event = { "InsertEnter", "User AstroFile" },

  opts = {
    disabled_filetypes = {
      "alpha",
      "snacks_picker_list",
      "ministarter",
      "help",
      "text",
      "markdown",
      "oil",
      "octo",
    },
  },
}
