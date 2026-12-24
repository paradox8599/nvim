; 标题搜索只取正文，按标题级别标记。代码块内的 # 注释不会匹配。
(atx_heading (atx_h1_marker) heading_content: (_) @h1)
(atx_heading (atx_h2_marker) heading_content: (_) @h2)
(atx_heading (atx_h3_marker) heading_content: (_) @h3)
(atx_heading (atx_h4_marker) heading_content: (_) @h4)
(atx_heading (atx_h5_marker) heading_content: (_) @h5)
(atx_heading (atx_h6_marker) heading_content: (_) @h6)

; 下划线式标题：等号对应一级，短横线对应二级。
(setext_heading heading_content: (_) @h1 (setext_h1_underline))
(setext_heading heading_content: (_) @h2 (setext_h2_underline))
