// 转场库 ②：有机遮罩擦除（沿菌丝 / 水流方向）
//
// 设计口径：0.35s 走完，边缘 2% 羽化，边缘带一道微光（不是纯 alpha 硬切）。
// 遮罩来源两种：
//   use_mask = 0 → 程序有机噪声（fbm，无需素材，先看效果用这个）
//   use_mask = 1 → mask_tex 的 R 通道（灰阶遮罩图；菌丝/水流形状，由美术出图）
//
// 用法：把本材质挂在要「被擦进来」的那层（TextureRect / ColorRect）上，
// 每帧改 progress 0→1；配合 scripts/fx/toolbox/mask_wipe.gd 使用最省事。
shader_type canvas_item;
render_mode blend_mix;

uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform int use_mask = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 direction = vec2(1.0, 0.0);     // 擦除推进方向（菌丝横向 / 水流向下用 (0,1)）
uniform float feather = 0.02;                // 边缘羽化：2%（画幅宽比例）
uniform float edge_glow = 0.55;              // 边缘微光强度
uniform vec4 glow_color : source_color = vec4(0.35, 0.88, 0.66, 1.0);
uniform float noise_scale = 3.2;             // 有机扰动频率
uniform float noise_amount = 0.22;           // 有机扰动幅度（0=直线擦除）
uniform float soft_top = 0.0;                // 额外顶部软过渡（可选）

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec4 col = texture(TEXTURE, UV);
	vec2 dir = normalize(direction + vec2(0.0001));
	// 沿方向的坐标：0 = 起点，1 = 终点
	float ax = dot(UV, abs(dir)) / max(dot(vec2(1.0), abs(dir)), 0.0001);

	float organic = 0.0;
	if (use_mask == 1) {
		// 遮罩图自己带形状：用它当「已经擦到的区域」的边界
		float m = texture(mask_tex, UV).r;
		organic = m;
	} else {
		organic = fbm(vec2(ax * noise_scale * 6.0, dot(UV, vec2(-dir.y, dir.x)) * noise_scale * 6.0));
	}
	// 推进边界：progress 从 -feather 走到 1+feather，保证头尾都干净
	float front = mix(-feather * 2.0, 1.0 + feather * 2.0, progress);
	float sample_pos = ax;
	if (use_mask == 1) {
		// 遮罩模式下用「遮罩值 vs 进度」比较，边界跟着遮罩形状走
		sample_pos = mix(ax, organic, 0.75);
	} else {
		sample_pos = ax + (organic - 0.5) * noise_amount;
	}
	float mask = smoothstep(front, front - feather, sample_pos);

	// 边缘微光：只在边界那一窄条，且只在被擦到的外侧一点
	float d = abs(sample_pos - front);
	float glow = exp(-pow(d / (feather * 1.6), 2.0)) * edge_glow * step(0.001, progress) * (1.0 - step(0.999, progress));

	vec3 rgb = col.rgb + glow_color.rgb * glow;
	COLOR = vec4(rgb, col.a * mask + glow * col.a * 0.25);
}
