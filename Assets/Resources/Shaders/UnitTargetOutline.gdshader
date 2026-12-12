shader_type canvas_item;

// 目标描边：把立绘画成纯色剪影，叠在原图后面并放大一点，露出的边就是描边。
// 贴图本身没有透明边距，所以不能用采样外圈的做法。

uniform vec4 line_color : source_color = vec4(1.0, 0.22, 0.18, 1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	COLOR = vec4(line_color.rgb, tex.a * line_color.a);
}
