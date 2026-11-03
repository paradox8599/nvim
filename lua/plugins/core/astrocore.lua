-- AstroCore provides a central place to modify mappings, vim options, autocommands, and more!
-- Configuration documentation can be found with `:h astrocore`

---@type LazySpec
return {
  "AstroNvim/astrocore",
  ---@type AstroCoreOpts
  opts = {
    -- Configure core features of AstroNvim
    features = {
      large_buf = { size = 1024 * 256, lines = 10000 }, -- set global limits for large files for disabling features like treesitter
      autopairs = true, -- enable autopairs at start
      cmp = true, -- enable completion at start
      diagnostics = true, -- enable diagnostics at startup
      highlighturl = true, -- highlight URLs at start
      notifications = true, -- enable notifications at start
      resession_enabled = true,
    },
    autocmds = {
      wrap_markdown_text = {
        {
          event = "FileType",
          pattern = { "markdown", "text" },
          desc = "Enable wrap for markdown and text",
          callback = function() vim.opt_local.wrap = true end,
        },
      },
    },
    -- Diagnostics configuration (for vim.diagnostics.config({...})) when diagnostics are on
    diagnostics = {
      virtual_text = false,
      virtual_lines = false,
      underline = true,
    },
    -- vim options can be configured here
    options = {
      opt = { -- vim.opt.<key>
        relativenumber = true, -- sets vim.opt.relativenumber
        number = true, -- sets vim.opt.number
        spell = false, -- sets vim.opt.spell
        signcolumn = "yes", -- sets vim.opt.signcolumn to yes
        wrap = false, -- sets vim.opt.wrap
        scrolloff = 8,

        clipboard = "", -- separate system & nvim clipboards
        conceallevel = 0,
        list = true,
        -- swapfile = true,
        -- backup = false,
        -- writebackup = false,
        laststatus = 3,
        -- shiftwidth = 2,
        -- mouse = "",
      },
      g = { -- vim.g.<key>
        -- configure global vim variables (vim.g)
        -- NOTE: `mapleader` and `maplocalleader` must be set in the AstroNvim opts or before `lazy.setup`
        -- This can be found in the `lua/lazy_setup.lua` file
      },
    },
    -- Mappings can be configured through AstroCore as well.
    -- NOTE: keycodes follow the casing in the vimdocs. For example, `<Leader>` must be capitalized
    mappings = {
      -- first key is the mode
      n = {
        ["<esc>"] = { "<cmd>nohlsearch<cr>", desc = "Clear search highlights" },
        -- second key is the lefthand side of the map
        J = { "mzJ`z", desc = "Keep cursor position when J" },
        ["<Leader>p"] = { '"_dP', desc = "Paste without yank" },
        ["<Leader>y"] = { '"+y', desc = "Yank to system clipboard" },
        ["<Leader>k"] = { "<cmd>b#<cr>", desc = "Last buffer" },
        ["<Leader>e"] = {
          function() require("snacks.picker").explorer() end,
          desc = "Toggle Explorer",
        },
        ["<Leader>o"] = {
          function()
            if vim.bo.filetype == "snacks_picker_list" then
              vim.cmd.wincmd "p"
            else
              require("snacks.picker").explorer { focus = "list" }
            end
          end,
          desc = "Toggle Explorer Focus",
        },
        ["<Leader>lc"] = { "<cmd>lsp restart<cr>", desc = "Restart LSP" },
        ["<Leader>uv"] = {
          function() require("tiny-inline-diagnostic").toggle() end,
          desc = "Toggle inline diagnostics",
        },

        -- navigate buffer tabs
        ["<tab>"] = { function() require("astrocore.buffer").nav(vim.v.count1) end, desc = "Next buffer" },
        ["<S-tab>"] = { function() require("astrocore.buffer").nav(-vim.v.count1) end, desc = "Previous buffer" },
        L = { function() require("astrocore.buffer").nav(vim.v.count1) end, desc = "Next buffer" },
        H = { function() require("astrocore.buffer").nav(-vim.v.count1) end, desc = "Previous buffer" },

        -- mappings seen under group name "Buffer"
        ["<Leader>bd"] = {
          function()
            require("astroui.status.heirline").buffer_picker(
              function(bufnr) require("astrocore.buffer").close(bufnr) end
            )
          end,
          desc = "Close buffer from tabline",
        },

        ["gr"] = { vim.lsp.buf.references, desc = "references" },

        -- tables with just a `desc` key will be registered with which-key if it's installed
        -- this is useful for naming menus
        -- ["<Leader>b"] = { desc = "Buffers" },

        -- setting a mapping to false will disable it
        -- ["<C-S>"] = false,
      },
      v = {
        ["<Leader>p"] = { '"_dP', desc = "Paste without yank" },
        ["<Leader>y"] = { '"+y', desc = "Yank to system clipboard" },
      },
      t = {
        ["<Tab>"] = { "<Tab>" },
        ["<C-i>"] = { "<cmd>hide<cr>" },
      },
    },
  },
}
