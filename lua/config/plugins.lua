-- Lazy 根据 require 加载插件。这里集中声明来源和手动更新时允许的版本范围。
return {
  { "folke/lazy.nvim", version = "11.x" },
  { "catppuccin/nvim", name = "catppuccin" },
  { "nvim-mini/mini.icons", version = "0.19" },
  { "folke/snacks.nvim", version = "2.x" },
  { "folke/which-key.nvim", version = "3.x" },
  { "sphamba/smear-cursor.nvim", version = "0.6" },

  -- 编辑、搜索与文件树。
  { "kylechui/nvim-surround", version = "4.x" },
  { "altermo/ultimate-autopair.nvim", branch = "v0.6" },
  "NMAC427/guess-indent.nvim",
  "windwp/nvim-ts-autotag",
  "monaqa/dial.nvim",
  "Wansmer/treesj",
  { "folke/todo-comments.nvim", version = "1.x" },
  { "MagicDuck/grug-far.nvim", version = "1.x" },
  { "lewis6991/gitsigns.nvim", version = "2.x" },
  {
    "nvim-neo-tree/neo-tree.nvim",
    version = "3.x",
    dependencies = { "nvim-lua/plenary.nvim", "MunifTanjim/nui.nvim" },
  },

  -- Mason 首次启动时，原生 LSP 也要能在运行路径中找到服务配置。
  {
    "mason-org/mason.nvim",
    version = "2.x",
    dependencies = { { "neovim/nvim-lspconfig", version = "2.x" } },
  },
  { "mason-org/mason-lspconfig.nvim", version = "2.x" },
  "b0o/SchemaStore.nvim",
  "stevearc/conform.nvim",
  { "nvim-treesitter/nvim-treesitter", branch = "main" },
  { "nvim-treesitter/nvim-treesitter-textobjects", branch = "main" },
  { "MeanderingProgrammer/render-markdown.nvim", version = "8.x" },
}
