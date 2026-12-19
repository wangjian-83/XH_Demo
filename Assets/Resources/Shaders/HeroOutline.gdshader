shader_type canvas_item;

// 英雄描边：在立绘透明度边缘外圈画一圈光，贴图向四周各留一点边距再拉伸，
// 这样描边能画到轮廓外面；strength 由脚本在被遮挡时淡入。

uniform vec4 glowColor : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 stepUv = vec2(0.03, 0.03);

void fragment() {
	float centerAlpha = texture(TEXTURE, UV).a;
	float ring = 0.0;
	for (int i = 0; i < 16; i++) {
		float angle = float(i) * 0.39269908;
		vec2 offset = vec2(cos(angle), sin(angle)) * stepUv;
		ring = max(ring, texture(TEXTURE, UV + offset).a);
		ring = max(ring, texture(TEXTURE, UV + offset * 0.55).a);
	}
	float edge = ring * (1.0 - smoothstep(0.08, 0.40, centerAlpha));
	COLOR = vec4(glowColor.rgb, edge * glowColor.a * strength);
}
