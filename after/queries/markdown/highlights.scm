; extends

; 嵌入语言可能给代码注释加 @spell，Markdown 中按整个代码块排除。
([(fenced_code_block) (indented_code_block)] @nospell
  (#set! priority 200))
