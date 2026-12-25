-- 在内置 EditorConfig 之后注册缩进检测，项目已指定缩进时沿用项目设置。
vim.pack.add { "https://github.com/NMAC427/guess-indent.nvim" }

require("guess-indent").setup {
  -- 保留插件默认排除项，跳过 Markdown、纯文本和未识别类型，避免把列表或对齐当作缩进。
  filetype_exclude = { "netrw", "tutor", "markdown", "text", "" },
}
