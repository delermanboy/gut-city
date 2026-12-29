shader_type canvas_item;
// 遮罩擦除转场（视频师）：新镜头沿指定方向「擦」进来，边缘带菌丝状不规则毛边。
// 挂在入场镜头的 TextureRect 上；progress 0→1 完成揭示。
// 方向按菌丝 / 水流走向给角度，别用默认从上到下。

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float angle_deg = 40.0;      // 擦除推进方向（0=向右，90=向下）
uniform float softness = 0.14;       // 软边宽度
uniform float edge_noise = 0.16;     // 毛边幅度
uniform vec2 noise_cells = vec2(26.0, 15.0);

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);

	// 用屏幕空间算方向，避免 TextureRect 的 cover 裁切让 UV 不再是 0..1。
	// 把投影归一化到 0..1：progress 从 0 走到 1 正好扫完整屏，进度和画面位置线性对应。
	vec2 dir = vec2(cos(radians(angle_deg)), sin(radians(angle_deg)));
	float half_extent = 0.5 * (abs(dir.x) + abs(dir.y));
	float d = dot(SCREEN_UV - vec2(0.5), dir) / half_extent * 0.5 + 0.5;

	// 菌丝状毛边：两档格子噪声叠
	float n = hash2(floor(SCREEN_UV * noise_cells));
	float n2 = hash2(floor(SCREEN_UV * noise_cells * 2.7) + 11.0);
	d += (n * 0.7 + n2 * 0.3 - 0.5) * edge_noise;

	float m = smoothstep(progress - softness, progress + softness, d);

	COLOR = vec4(c.rgb, c.a * (1.0 - m));
}
