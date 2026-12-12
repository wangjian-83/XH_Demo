shader_type canvas_item;

// 地下透视角落光晕：不依赖贴图，按格子画一圈很淡的径向柔光。
// 颜色与强度由运行时按挖掘等级写入；alpha 中心最高、边缘归零，不遮地面。

uniform vec4 glow_color : source_color = vec4(1.0, 0.86, 0.48, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.55;
uniform float softness : hint_range(0.2, 1.0) = 0.85;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv);
	float core = 1.0 - smoothstep(softness * 0.35, 1.0, d);
	float falloff = pow(max(core, 0.0), 1.8);
	COLOR = vec4(glow_color.rgb, glow_color.a * falloff * intensity);
}
