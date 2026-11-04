return {
  "folke/snacks.nvim",

  dependencies = {
    -- disables duplicate plugins
    { "akinsho/toggleterm.nvim", enabled = false, optional = true },
  },

  priority = 1000,
  lazy = false,

  keys = {
    { "<leader>f;", function() require("snacks.picker").pickers() end, desc = "Find Picker Sources" },
    { "<leader>fp", function() require("snacks.picker").projects() end, desc = "Find Projects" },
    { "<leader>fi", function() require("snacks.picker").icons() end, desc = "Find Icons" },
    {
      "<leader>ft",
      function()
        if not package.loaded["todo-comments"] then require("lazy").load { plugins = { "todo-comments.nvim" } } end
        ---@diagnostic disable-next-line: undefined-field
        require("snacks.picker").todo_comments()
      end,
      desc = "Find TODOs",
    },
    { "<leader>fT", function() require("snacks.picker").colorschemes() end, desc = "Find Themes" },
    { "<leader>fm", function() require("snacks.picker").marks() end, desc = "Find Marks" },
    { "<leader>fd", function() require("snacks.picker").diagnostics_buffer() end, desc = "Find Buffer Diagnostics" },
    { "<leader>gb", function() require("snacks").git.blame_line() end, desc = "Git blame line" },
    { "<leader>gf", function() require("snacks").lazygit.log_file() end, desc = "Lazygit Current File History" },
    { "<leader>gl", function() require("snacks").lazygit.log() end, desc = "Lazygit Log (cwd)" },
    { "<leader>br", function() require("snacks").rename.rename_file() end, desc = "Rename File" },
    -- { "<leader>h", function() require("snacks").dashboard() end, desc = "Dashboard" },
    {
      "]]",
      function() require("snacks").words.jump(vim.v.count1) end,
      desc = "Next Reference",
      mode = { "n", "t" },
    },
    {
      "[[",
      function() require("snacks").words.jump(-vim.v.count1) end,
      desc = "Prev Reference",
      mode = { "n", "t" },
    },

    { "<leader>.", function() require("snacks").scratch() end, desc = "Toggle Scratch Buffer" },
    { "<leader>,", function() require("snacks").scratch.select() end, desc = "Select Scratch Buffer" },

    -- [[Terminals]]

    {
      "<leader>gg",
      function() require("snacks").lazygit() end,
      desc = "LazyGit",
      mode = { "n" },
    },

    {
      "<leader>td",
      function() require("snacks").terminal.toggle "lazydocker" end,
      desc = "LazyDocker",
    },

    {
      "<leader>tw",
      function() require("snacks").terminal.toggle "yazi" end,
      desc = "Yazi",
    },

    {
      "<leader>tb",
      function() require("snacks").terminal.toggle "btm" end,
      desc = "Btm",
    },

    {
      "<leader>tq",
      function()
        require("snacks").terminal.toggle("lazysql", {
          win = { position = "right", width = 0.4 },
        })
      end,
      desc = "LazySQL",
    },

    {
      "<Leader>ga",
      function()
        local prompt = [[
Inspect git status and the staged diff first.
If there are staged changes:
- Check whether they form a coherent, self-contained commit with no missing required changes.
- If suitable, commit only the staged changes. Do not stage, unstage, or modify files, or include unstaged changes.
- Otherwise, refuse and explain why, leaving the index and working tree unchanged.
If there are no staged changes, commit the working tree changes in logical groups.
Non-interactive: never ask questions or use interactive tools.
Commit, or refuse with a reason if clarification is needed or committing is unsafe.
Do not preflight Git identity or hooks; investigate only if the commit fails. Never bypass hooks.
Do not push.
]]
        require("snacks").terminal.toggle(
          "opencode run --auto --model o/deepseek-v4.1-flash " .. vim.fn.shellescape(prompt) .. " && read",
          { win = { position = "float", width = 0.4, height = 0.4 } }
        )
      end,
      desc = "OpenCode commit",
    },
  },

  opts = {
    bigfile = { notify = true, size = 1 * 1024 * 1024 },
    dim = { enabled = true }, -- dim inactive windows (replaces vimade)
    explorer = {
      enabled = true,
      replace_netrw = true, -- replaces netrw like neo-tree did
      trash = true, -- use system trash when deleting
    },
    picker = {
      sources = {
        explorer = {
          -- Feature .env files in the explorer (was neo-tree always_show)
          include = {
            ".env",
            ".env.production",
            ".env.development",
            ".env.prod",
            ".env.dev",
            ".env.staging",
            ".env.preview",
            ".env.local",
            ".env.example",
            ".env.test",
          },
          -- <C-q> sends the whole tree into the quickfix window (useless
          -- here, easy to hit by accident and hard to close)
          win = {
            input = { keys = { ["<c-q>"] = false } },
            list = { keys = { ["<c-q>"] = false } },
          },
        },
      },
    },
    git = { enabled = true },
    lazygit = { enabled = true },
    quickfile = { enabled = true },
    words = {
      enabled = true,
      debounce = 200, -- time in ms to wait before updating
      notify_jump = false, -- show a notification when jumping
      notify_end = true, -- show a notification when reaching the end
      foldopen = true, -- open folds after jumping
      jumplist = true, -- set jump point before jumping
      modes = { "n", "i", "c" }, -- modes to show references
    },
    terminal = { enabled = true },
    scratch = {},

    indent = {
      enabled = true,
      animate = {
        enabled = true,
        style = "down",
        duration = { step = 20, total = 120 },
      },
      scope = { enabled = true, underline = false },
      chunk = {
        enabled = false,
        char = {
          corner_top = "╭", -- "┌"
          corner_bottom = "╰", -- "└"
          horizontal = "─",
          vertical = "│",
          arrow = ">",
        },
      },
    },

    -- https://github.com/folke/snacks.nvim/blob/main/docs/dashboard.md
    dashboard = {
      enabled = true,
      preset = {
        keys = {
          { icon = " ", key = "f", desc = "Find File", action = ":lua Snacks.dashboard.pick('files')" },
          { icon = " ", key = "n", desc = "New File", action = ":ene | startinsert" },
          { icon = " ", key = "g", desc = "Find Text", action = ":lua Snacks.dashboard.pick('live_grep')" },
          { icon = " ", key = "r", desc = "Recent Files", action = ":lua Snacks.dashboard.pick('oldfiles')" },
          {
            icon = " ",
            key = "c",
            desc = "Config",
            action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})",
          },
          { icon = " ", key = "s", desc = "Restore Session", section = "session" },
          { icon = "󰒲 ", key = "L", desc = "Lazy", action = ":Lazy", enabled = package.loaded.lazy ~= nil },
          { icon = " ", key = "q", desc = "Quit", action = ":qa" },
        },
        header = [[

███╗   ██╗███████╗ ██████╗ ██╗   ██╗██╗███╗   ███╗
████╗  ██║██╔════╝██╔═══██╗██║   ██║██║████╗ ████║
██╔██╗ ██║█████╗  ██║   ██║██║   ██║██║██╔████╔██║
██║╚██╗██║██╔══╝  ██║   ██║╚██╗ ██╔╝██║██║╚██╔╝██║
██║ ╚████║███████╗╚██████╔╝ ╚████╔╝ ██║██║ ╚═╝ ██║
╚═╝  ╚═══╝╚══════╝ ╚═════╝   ╚═══╝  ╚═╝╚═╝     ╚═╝
]],
      },
      sections = {
        { section = "header" },
        { section = "keys", gap = 1, padding = 2 },
        {
          pane = 1,
          gap = 1,
          icon = " ",
          title = " Recent",
          section = "recent_files",
          indent = 4,
          padding = 1,
        },
        {
          pane = 1,
          gap = 1,
          icon = " ",
          title = " Projects",
          section = "projects",
          indent = 4,
          padding = 1,
        },
        { section = "startup" },
      },
    },
  },
}
