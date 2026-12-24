; 替换内置 Markdown 折叠规则。列表随所在章节折叠，不单独占一层。
([
  (section)
  (fenced_code_block)
  (indented_code_block)
] @fold
  ; 末尾空行留在折叠范围外，保持相邻章节之间的间距。
  (#trim! @fold))
