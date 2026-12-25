-- 各套深色主题的局部微调。保留正文和背景，浅色模式沿用主题自己的配色。

-- 相对行号和普通行号用同一颜色，当前行号仍由主题突出显示。
local function numbers(fg)
  vim.api.nvim_set_hl(0, "LineNr", { fg = fg })
  vim.api.nvim_set_hl(0, "LineNrAbove", { link = "LineNr" })
  vim.api.nvim_set_hl(0, "LineNrBelow", { link = "LineNr" })
end

-- 标题源码与渲染文字同色，整行底色只在阅读时显示。
local function heading(level, fg, bg)
  local group = "@markup.heading." .. level .. ".markdown"
  local rendered = "RenderMarkdownH" .. level
  vim.api.nvim_set_hl(0, group, { fg = fg, bold = true })
  vim.api.nvim_set_hl(0, rendered, { link = group })
  vim.api.nvim_set_hl(0, rendered .. "Bg", { bg = bg })
end

-- 切换主题或终端背景时，按实际加载的配色应用。
return function()
  if vim.o.background ~= "dark" or not vim.o.termguicolors then return end
  local name = vim.g.colors_name
  if name == "catppuccin" then
    -- Mocha：提亮行号和浮窗正文，注释用斜体区分。
    numbers "#6c7086"
    vim.api.nvim_set_hl(0, "NormalFloat", { fg = "#cdd6f4", bg = "#181825" })
    vim.api.nvim_set_hl(0, "Comment", { fg = "#9399b2", italic = true })

    -- 内置配色把变量、参数和字段都关联到 Identifier。让语义高亮与语法高亮保持一致。
    vim.api.nvim_set_hl(0, "@variable", { fg = "#cdd6f4" })
    vim.api.nvim_set_hl(0, "@variable.parameter", { fg = "#eba0ac" })
    vim.api.nvim_set_hl(0, "@property", { fg = "#b4befe" })
    vim.api.nvim_set_hl(0, "@variable.member", { link = "@property" })
    vim.api.nvim_set_hl(0, "@lsp.type.variable", { link = "@variable" })
    vim.api.nvim_set_hl(0, "@lsp.type.parameter", { link = "@variable.parameter" })
    vim.api.nvim_set_hl(0, "@lsp.type.property", { link = "@property" })
    vim.api.nvim_set_hl(0, "@constant.builtin", { link = "Constant" })

    -- Markdown 标题用较淡的底色，粗体和链接用淡紫色，行内代码单独提亮。
    heading(1, "#89b4fa", "#242c42")
    heading(2, "#a6e3a1", "#232f31")
    heading(3, "#fab387", "#352a30")
    vim.api.nvim_set_hl(0, "@markup.strong", { fg = "#b4befe", bold = true })
    vim.api.nvim_set_hl(0, "@markup.link.label.markdown_inline", { fg = "#b4befe" })
    vim.api.nvim_set_hl(0, "@markup.raw.markdown_inline", { link = "String" })
    vim.api.nvim_set_hl(0, "RenderMarkdownCodeInline", { bg = "#313244" })
    -- 代码块默认继承 Comment，单独设色以免整段代码都变成斜体。
    vim.api.nvim_set_hl(0, "@markup.raw.block.markdown", { fg = "#9399b2" })

    -- 列表标记用青色，已完成和待办任务分别用绿色和灰色。
    vim.api.nvim_set_hl(0, "RenderMarkdownBullet", { fg = "#89dceb" })
    vim.api.nvim_set_hl(0, "RenderMarkdownChecked", { fg = "#a6e3a1" })
    vim.api.nvim_set_hl(0, "RenderMarkdownUnchecked", { fg = "#7f849c" })
  elseif name == "tokyonight-night" then
    -- Night：保留原有的标题色，只提亮行号和蓝灰色斜体注释。
    numbers "#616d90"
    vim.api.nvim_set_hl(0, "Comment", { fg = "#818db2", italic = true })
  elseif name == "vscode" then
    -- VS Code：用语法配色中的浅蓝、青绿和暖黄区分标题层次。
    numbers "#747474"
    heading(1, "#9cdcfe", "#25313b")
    heading(2, "#4ec9b0", "#20332f")
    heading(3, "#dcdcaa", "#323128")
  elseif name == "astrodark" then
    -- Astrodark：保留原版语法色和标题层次，提亮灰色的辅助文字。
    numbers "#606673"
    vim.api.nvim_set_hl(0, "Comment", { fg = "#858b98", italic = true })
  end
end
