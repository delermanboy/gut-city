shader_type canvas_item;
// 宣传片叠加层 3/3 + 后处理：胶片颗粒 / 色差 / 暗角呼吸 / 镜头光晕（视频师）
// 挂在最顶层全屏 ColorRect 上，采样屏幕纹理做统一后处理。
// 顺序：色差 → 暗角 → 光晕 → 颗粒（颗粒最后加，保证是「覆在成片上的胶片」而不是被暗角吃掉）。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

uniform vec2 res = vec2(1920.0, 1080.0);

// 胶片颗粒（Chief 定 8%）
uniform float grain_amt : hint_range(0.0, 0.30) = 0.08;

// 色差：只在切点瞬间 0–0.4px，平时 0
uniform float ca_px : hint_range(0.0, 1.5) = 0.0;

// 暗角强度（随情绪呼吸）
uniform float vignette : hint_range(0.0, 1.0) = 0.30;

// 镜头光晕：横扫位置（UV.x），>1.2 视为关闭
uniform float flare_pos = 2.0;
uniform float flare_amt : hint_range(0.0, 1.0) = 0.0;

// 时间（由脚本写入，保证和固定帧率录制的帧号严格对齐）
uniform float time_s = 0.0;

float hash2(vec2 p) {
	p = fract(p * vec2(443.897, 441.423));
	p += dot(p, p + 19.19);
	return fract((p.x + p.y) * p.x);
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// ── 色差 ──
	vec2 off = vec2(ca_px / max(res.x, 1.0), ca_px * 0.35 / max(res.y, 1.0));
	vec3 c;
	c.r = texture(screen_tex, uv + off).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - off).b;

	// ── 暗角（宽银幕感的椭圆，不是圆）──
	vec2 d = uv - 0.5;
	float r = length(d * vec2(1.0, 1.28));
	c *= 1.0 - vignette * smoothstep(0.26, 0.84, r);

	// ── 镜头光晕：横向变形光带，纵向软化 ──
	if (flare_amt > 0.001 && flare_pos < 1.6) {
		float dx = uv.x - flare_pos;
		float band = exp(-dx * dx * 62.0);
		float vert = exp(-pow((uv.y - 0.40) / 0.30, 2.0));
		c += vec3(1.0, 0.94, 0.82) * band * vert * flare_amt * 0.40;
	}

	// ── 胶片颗粒 ──
	float n = hash2(uv * res * 0.72 + vec2(time_s * 61.7, time_s * 37.3));
	c += (n - 0.5) * grain_amt * 1.6;

	COLOR = vec4(clamp(c, vec3(0.0), vec3(1.0)), 1.0);
}
