---@type LazySpec
return {
  "yochem/jq-playground.nvim",

  keys = {
    { "<leader>zj", vim.cmd.JqPlayground, desc = "[J]q playground" },
  },

  config = function(_, opts)
    require("jq-playground").setup(opts)
    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("jq_playground_keymaps", { clear = true }),
      pattern = { "jq", "yq" },
      callback = function(args)
        if vim.b[args.buf].jqplayground_inputbuf then
          vim.keymap.set("n", "R", "<Plug>(JqPlaygroundRunQuery)", { buffer = args.buf, desc = "Run Jq query" })
        end
      end,
    })
  end,

  opts = {
    -- cmd = { "jq" },
    -- output_window = {
    --   split_direction = "right",
    --   width = nil,
    --   height = nil,
    -- },
    -- query_window = {
    --   split_direction = "bottom",
    --   width = nil,
    --   height = 0.3,
    -- },
    disable_default_keymap = true,
  },
}
