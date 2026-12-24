-- 插入模式自动配对。沿用原来的括号平衡、对称空格、成对删除和跨引号跳转。
vim.pack.add {
  -- 上游按分支发布，锁文件记录 v0.6 的具体版本。
  { src = "https://github.com/altermo/ultimate-autopair.nvim", version = "v0.6" },
}

local autopairs = require "ultimate-autopair"
autopairs.init {
  autopairs.extend_default {
    -- 命令行和搜索保持原生输入。
    cmap = false,
    extensions = {
      -- 跳过特殊缓冲区和 Tree-sitter 能识别的注释。
      cond = {
        cond = function(fn)
          return vim.bo.buftype == ""
            and not fn.in_node { "comment", "line_comment", "block_comment" }
        end,
      },
      -- 输入外层右括号时，允许越过中间的闭合引号。
      fly = { nofilter = true },
    },
    config_internal_pairs = {
      { '"', '"', fly = true },
      { "'", "'", fly = true },
    },
  },
  -- 回车由配对插件统一处理。补全菜单可见时优先取消候选并换行，否则按括号规则展开。
  {
    profile = "raw",
    {
      p = 20,
      check = function(input)
        if input.key == "\r" and vim.fn.pumvisible() == 1 then return vim.keycode "<C-e><CR>" end
      end,
    },
  },
}
