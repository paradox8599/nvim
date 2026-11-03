-- Conform: non-LSP formatting (replaces none-ls)

---@type LazySpec
return {
  "stevearc/conform.nvim",
  cmd = "ConformInfo",
  keys = {
    {
      "<leader>f",
      function() require("conform").format { async = true, lsp_format = "fallback" } end,
      desc = "Format buffer",
    },
  },
  opts = {
    -- Match astrolsp's format_on_save behavior (disabled by default)
    format_on_save = false,
    formatters_by_ft = {
      nix = { "nixfmt" },
      lua = { "stylua" },
    },
  },
}
