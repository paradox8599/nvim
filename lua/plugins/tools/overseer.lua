-- task runner

---@type LazySpec
return {
  "stevearc/overseer.nvim",
  cmd = {
    "OverseerOpen",
    "OverseerClose",
    "OverseerToggle",
    "OverseerRun",
    "OverseerShell",
    "OverseerTaskAction",
  },
  ---@module 'overseer'
  ---@type overseer.SetupOpts
  opts = {
    dap = false,
    task_list = {
      direction = "bottom",
      keymaps = {
        ["<C-k>"] = false,
        ["<C-j>"] = false,
        ["<C-p>"] = "keymap.scroll_output_up",
        ["<C-n>"] = "keymap.scroll_output_down",
      },
    },
  },
  dependencies = {
    { "AstroNvim/astroui", opts = { icons = { Overseer = "" } } },
    {
      "AstroNvim/astrocore",
      opts = function(_, opts)
        local maps = opts.mappings
        local prefix = "<leader>m"
        maps.n[prefix] = { desc = require("astroui").get_icon("Overseer", 1, true) .. "Overseer" }

        maps.n[prefix .. "t"] = { "<Cmd>OverseerToggle<CR>", desc = "Toggle Overseer" }
        maps.n[prefix .. "c"] = { "<Cmd>OverseerShell<CR>", desc = "Run Command" }
        maps.n[prefix .. "r"] = { "<Cmd>OverseerRun<CR>", desc = "Run Task" }
        maps.n[prefix .. "a"] = { "<Cmd>OverseerTaskAction<CR>", desc = "Task Action" }
        maps.n[prefix .. "i"] = { "<Cmd>checkhealth overseer<CR>", desc = "Overseer Health" }
      end,
    },
  },
  specs = {
    {
      "catppuccin",
      optional = true,
      opts = { integrations = { overseer = true } },
    },
  },
}
