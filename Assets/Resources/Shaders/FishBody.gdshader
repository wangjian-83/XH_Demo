shader_type canvas_item;

// 鱼身本身：只做两件事。
// 1. 裁水面：鱼沉回去的时候是被水一寸寸吃掉的，不是一整张图突然消失。
//    鱼在跳的过程中一直在转，所以裁切线必须在世界坐标里给，不能在图的局部坐标里给。
// 2. 补弯曲：只有"直"和"弯"两张图，中间没有过渡帧，换图那一下会硬跳。
//    按目标曲率再顶点弯一点点（顶点弯的符号和大小由脚本按当前显示哪张图算），
//    曲率这条线就连续了。两张图加起来还是两张。

instance uniform float water_y = 1000000.0;
instance uniform float clip_soft = 2.5;
instance uniform float bend_px = 0.0;

varying float submerge;

void vertex() {
	// 图顶端是头、底端是尾：以头为轴，越往尾弯得越多。
	float down = UV.y;
	VERTEX.x += bend_px * down * down;
	vec2 world = (MODEL_MATRIX * vec4(VERTEX.xy, 0.0, 1.0)).xy;
	submerge = smoothstep(water_y - clip_soft, water_y + clip_soft, world.y);
}

void fragment() {
	COLOR = texture(TEXTURE, UV);
	COLOR.a *= 1.0 - submerge;
}
