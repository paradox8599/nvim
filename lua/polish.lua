for _, key in ipairs { "<leader>fl", "gra", "grr", "grn" } do
  pcall(vim.keymap.del, "n", key)
end

-- vim.api.nvim_create_autocmd("BufEnter", {
--   callback = function() vim.lsp.enable("eslint", false) end,
-- })

-- ============================================================
-- .ipynb notebook viewer/editor via jupytext CLI (zero-plugin)
-- Opens .ipynb as python percent-format, converts back on save
-- ============================================================

vim.api.nvim_create_augroup("jupytext_ipynb", { clear = true })

vim.api.nvim_create_autocmd("BufReadCmd", {
  group = "jupytext_ipynb",
  pattern = "*.ipynb",
  callback = function(args)
    local file = vim.fn.expand(args.file)
    local _, _, stat_error = vim.uv.fs_stat(file)
    if stat_error == "ENOENT" then
      vim.b[args.buf].jupytext_read_failed = false
      vim.bo[args.buf].filetype = "python"
      return
    end
    local ok, stdout = pcall(vim.fn.system, { "jupytext", "--to", "py:percent", "--output", "-", file })
    if not ok or vim.v.shell_error ~= 0 then
      vim.b[args.buf].jupytext_read_failed = true
      vim.notify("jupytext: " .. vim.trim(stdout), vim.log.levels.ERROR)
      vim.api.nvim_buf_set_lines(args.buf, 0, -1, false, { "# jupytext error reading " .. file })
      return
    end
    vim.api.nvim_buf_set_lines(args.buf, 0, -1, false, vim.split(stdout, "\n"))
    vim.b[args.buf].jupytext_read_failed = false
    vim.bo[args.buf].filetype = "python"
    vim.bo[args.buf].modified = false
    vim.api.nvim_buf_set_name(args.buf, file)
  end,
})

vim.api.nvim_create_autocmd("BufWriteCmd", {
  group = "jupytext_ipynb",
  pattern = "*.ipynb",
  callback = function(args)
    if vim.b[args.buf].jupytext_read_failed then
      vim.notify("jupytext: refusing to overwrite a notebook that failed to load", vim.log.levels.ERROR)
      return
    end
    local file = vim.fn.expand(args.file)
    local lines = vim.api.nvim_buf_get_lines(args.buf, 0, -1, false)
    local ok, stdout = pcall(
      vim.fn.system,
      { "jupytext", "--update", "--from", "py:percent", "--to", "notebook", "--output", file, "-" },
      lines
    )
    if not ok or vim.v.shell_error ~= 0 then
      vim.notify("jupytext: " .. vim.trim(stdout), vim.log.levels.ERROR)
      return
    end
    vim.bo[args.buf].modified = false
  end,
})
