---@type LazySpec
return {
  "mrjones2014/smart-splits.nvim",
  tag = "v2.1.1-final",
  config = function() end,
  keys = {
    { "<C-h>", function() require("smart-splits").move_cursor_left() end, desc = "Focus split left" },
    { "<C-j>", function() require("smart-splits").move_cursor_down() end, desc = "Focus split down" },
    { "<C-k>", function() require("smart-splits").move_cursor_up() end, desc = "Focus split up" },
    { "<C-l>", function() require("smart-splits").move_cursor_right() end, desc = "Focus split right" },
    { "<A-h>", function() require("smart-splits").resize_left() end, desc = "Resize left" },
    { "<A-j>", function() require("smart-splits").resize_down() end, desc = "Resize down" },
    { "<A-k>", function() require("smart-splits").resize_up() end, desc = "Resize up" },
    { "<A-l>", function() require("smart-splits").resize_right() end, desc = "Resize right" },
    { "<leader><leader>h", function() require("smart-splits").swap_buf_left() end, desc = "Swap buffer left" },
    { "<leader><leader>j", function() require("smart-splits").swap_buf_down() end, desc = "Swap buffer down" },
    { "<leader><leader>k", function() require("smart-splits").swap_buf_up() end, desc = "Swap buffer up" },
    { "<leader><leader>l", function() require("smart-splits").swap_buf_right() end, desc = "Swap buffer right" },
  },
}
