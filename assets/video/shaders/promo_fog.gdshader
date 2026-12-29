shader_type canvas_item;
// 宣传片叠加层 2/3：体积雾层（视频师）
// fbm 噪声双层滚动，上密下薄（贴地雾），给静态底图「空气在动」的错觉。

uniform float intensity : hint_range(0.0, 1.0) = 0.26;
uniform vec3 tint = vec3(0.62, 0.80, 0.92);
uniform float drift_x = 0.030;
uniform float drift_y = 0.014;
uniform float scale = 2.6;
uniform float alpha_pow = 2.0;
uniform float time_s = 0.0;      // 由脚本按帧号写入，保证逐帧可复现

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = UV * scale + vec2(time_s * drift_x, time_s * drift_y);
	float f = fbm(p + fbm(p * 1.7 + vec2(3.1, 1.7)));

	float a = pow(smoothstep(0.28, 0.96, f), alpha_pow);

	// 上密下薄：底部留出干净的地面
	a *= 0.42 + 0.58 * smoothstep(1.05, 0.10, UV.y);

	COLOR = vec4(tint, a * intensity);
}
