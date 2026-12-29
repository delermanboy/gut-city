// 章节卡底纹（三风格）：
//   style 0 = 碑刻（冷石、凿痕、矿斑）
//   style 1 = 木牌（暖木、年轮、烙痕）
//   style 2 = 墨书（宣纸、纤维、淡墨洗）
// 纯程序纹理，不依赖生图；参数走 uniform，便于逐章调色。
shader_type canvas_item;
render_mode blend_mix;

uniform int style = 0;
uniform float time_s = 0.0;

uniform vec4 base_color : source_color = vec4(0.055, 0.075, 0.098, 1.0);
uniform vec4 alt_color : source_color = vec4(0.105, 0.125, 0.145, 1.0);
uniform vec4 wash_color : source_color = vec4(0.851, 0.561, 0.161, 1.0);
uniform float wash_strength = 0.10;      // 章节主题色的底噪（油雨=琥珀）
uniform float grain_amount = 0.16;
uniform float vignette = 0.55;
uniform float texture_scale = 1.0;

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
	for (int i = 0; i < 5; i++) {
		v += amp * vnoise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * vec2(1280.0, 720.0) / 720.0 * texture_scale;

	vec3 col = base_color.rgb;
	float grain = 0.0;

	if (style == 0) {
		// 碑刻：冷石。低频矿斑 + 横向凿痕 + 细颗粒
		float mottle = fbm(p * 3.2);
		col = mix(base_color.rgb, alt_color.rgb, mottle);
		// 粗糙凿痕：横向细纹，缓一点，别像扫描线
		float chisel = fbm(vec2(p.x * 2.0, p.y * 34.0));
		col *= 0.94 + 0.12 * chisel;
		// 石面斜向裂纹（很淡，别抢字）
		float crack = 1.0 - smoothstep(0.0, 0.012, abs(fbm(p * 5.5) - 0.5));
		col *= 1.0 - 0.35 * crack * 0.5;
		grain = fbm(p * 180.0) - 0.5;
	} else if (style == 1) {
		// 木牌：暖木。年轮（正弦 + 噪声扭曲）+ 木纤维 + 板缝
		float rings = sin((p.y * 7.0 + fbm(p * 2.4) * 6.0) * 3.14159) * 0.5 + 0.5;
		col = mix(base_color.rgb, alt_color.rgb, rings * 0.75 + 0.15);
		float fiber = fbm(vec2(p.x * 40.0, p.y * 3.0));
		col *= 0.95 + 0.10 * fiber;
		// 板缝：横板拼接的黑缝 + 缝下一道亮边（木牌语言）
		float board = p.y * 4.0 + fbm(vec2(p.x * 1.5, 7.0)) * 0.12;
		float d = abs(fract(board) - 0.5);
		float seam = smoothstep(0.455, 0.5, d);
		col *= 1.0 - 0.34 * seam;
		float lip = smoothstep(0.42, 0.455, d) * (1.0 - seam);
		col += alt_color.rgb * lip * 0.18;
		grain = fbm(p * 120.0) - 0.5;
	} else {
		// 墨书：宣纸。米底 + 纤维 + 淡墨晕
		float wash = fbm(p * 1.6);
		col = mix(base_color.rgb, alt_color.rgb, wash * 0.55);
		float fiber = fbm(vec2(p.x * 60.0, p.y * 18.0));
		col *= 0.97 + 0.06 * (fiber - 0.5);
		float blot = smoothstep(0.62, 0.78, fbm(p * 0.9 + 11.0));
		col = mix(col, col * 0.72, blot * 0.55);
		grain = fbm(p * 160.0) - 0.5;
	}

	// 章节主题色的环境光（油雨=琥珀自下而上渗一点，别成滤镜）
	float warm = smoothstep(0.25, 1.0, uv.y) * wash_strength * (0.6 + 0.4 * fbm(p * 1.2 + 3.0));
	col = mix(col, wash_color.rgb, warm);

	// 颗粒
	col += grain * grain_amount;

	// 暗角
	vec2 d = (uv - 0.5) * vec2(1.0, 1.25);
	float vig = smoothstep(0.30, 0.95, length(d));
	col *= 1.0 - vig * vignette;

	COLOR = vec4(col, 1.0);
}
