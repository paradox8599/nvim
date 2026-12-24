; 标题节点保留完整行范围，包括空标题和下划线。代码块内的 # 注释不会匹配。
(atx_heading (atx_h1_marker)) @h1
(atx_heading (atx_h2_marker)) @h2
(atx_heading (atx_h3_marker)) @h3
(atx_heading (atx_h4_marker)) @h4
(atx_heading (atx_h5_marker)) @h5
(atx_heading (atx_h6_marker)) @h6

; 下划线式标题：等号对应一级，短横线对应二级。
(setext_heading (setext_h1_underline)) @h1
(setext_heading (setext_h2_underline)) @h2
