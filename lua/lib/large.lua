-- Tree-sitter 高亮和自动配对共用大文件阈值。读取缓冲区偏移，不复制正文或重新读盘。
return function(buf)
  local lines = vim.api.nvim_buf_line_count(buf)
  return lines >= 10000 or vim.api.nvim_buf_get_offset(buf, lines) >= 256 * 1024
end
