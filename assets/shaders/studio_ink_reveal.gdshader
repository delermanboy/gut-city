// 《菌邻城下》启动演出 · 炎途有光徽章片头
//
// 素材已换成 `assets/branding/logo_yantu_clean_1024.png`（1024²，**带 alpha**，圆形金属币章）。
// 旧版是 wip_studio_inky_v1.png（无 alpha 的墨迹图），靠亮度键控 + 上下分层切开「两字层/横笔层」；
// 那套对币章会把藏青环键成透明、还会在 y=0.595 处把币横切两半，已按下述口径改掉：
//   · 用贴图自带 alpha（c.a），不再靠亮度键控（luma_low/high 压到 0，等于不键控）；
//   · split_y 挪到 1.10（画面外）→ 只走「字层」径向洇出这一路，分层逻辑失效但不伤图；
//   · STUDIO 小字区域挪到画面外（假 logo 上的 STUDIO 字样已作废，不许再出现）；
//   · scatter（墨点散开）由脚本置 0 —— 金属币不存在墨点。
//
// 保留的那一拍：徽章从中心向外洇出（char_reveal 0→1），对币章仍然成立。

shader_type canvas_item;

uniform float char_reveal : hint_range(0.0, 1.0) = 0.0;
uniform float stroke_reveal : hint_range(0.0, 1.0) = 0.0;
uniform float studio_alpha : hint_range(0.0, 1.0) = 0.0;
// 「墨迹散开」过渡强度：由时间直接驱动（不跟 reveal 挂钩）。
uniform float scatter : hint_range(0.0, 1.0) = 0.0;

// 键控：币章用自带 alpha，这里压到「不做键控」
uniform float luma_low : hint_range(0.0, 1.0) = 0.0;
uniform float luma_high : hint_range(0.0, 1.0) = 0.02;

// 上下分层：挪到画面外 → 全部按「字层」处理，避免把币横切
uniform float split_y : hint_range(0.0, 1.2) = 1.10;
uniform float split_feather : hint_range(0.0, 0.1) = 0.0;

// 从币心向外洇开（币半径 0.48，r_max 取 0.75 保证铺满）
uniform vec2 char_center = vec2(0.5, 0.5);
uniform float char_r_max : hint_range(0.1, 1.0) = 0.75;
uniform float char_feather : hint_range(0.01, 0.4) = 0.10;

// 横笔右→左（币章不用，保留接口）
uniform float stroke_right : hint_range(0.0, 1.2) = 1.02;
uniform float stroke_left : hint_range(-0.1, 0.6) = 0.02;
uniform float stroke_feather : hint_range(0.01, 0.3) = 0.055;

// 「STUDIO 小字」区域：挪到画面外，永不可见
uniform vec2 studio_min = vec2(2.0, 2.0);
uniform vec2 studio_max = vec2(3.0, 3.0);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 平滑值噪声：最近邻 hash 会在墨迹边缘产生方块状像素块（像数字伪影），必须插值
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float ink = smoothstep(luma_low, luma_high, l);

	// 平滑噪声：只让墨迹边缘不整齐，不随时间变化，避免闪烁与方块感
	float n = vnoise(UV * 26.0) - 0.5;

	// ① 两个字：从中心向外
	vec2 d = (UV - char_center) * vec2(1.0, 1.45);
	float r = length(d) + n * 0.075;
	float R = char_reveal * char_r_max;
	float m_char = 1.0 - smoothstep(R - char_feather, R, r);

	// ①b 极短的「墨迹散开」过渡：先出较密的墨点（读得出笔画），再聚成实笔。
	// 压到 0.6s 后，没这一段会出现「空帧 → 整字」的生硬跳变；但太稀又会像划痕，所以密度要够。
	if (scatter > 0.001) {
		float sp = vnoise(UV * 62.0 + vec2(7.3, 3.1));
		float th = mix(0.62, 0.0, 1.0 - scatter);
		float speck = smoothstep(th, th + 0.07, sp);
		m_char = max(m_char, speck * scatter * 0.92);
	}

	// ② 横笔：cut 从右往左移，笔头处带一点毛边
	float cut = mix(stroke_right, stroke_left, stroke_reveal);
	float m_stroke = smoothstep(cut - stroke_feather, cut + (n + 0.5) * 0.035, UV.x);

	// ③ STUDIO 小字单独一路，等静止拍再淡入
	float in_studio = step(studio_min.x, UV.x) * step(studio_min.y, UV.y)
		* step(UV.x, studio_max.x) * step(UV.y, studio_max.y);
	float m_studio = in_studio * studio_alpha;

	// 分层合成：字层在上、横笔层在下，交界留一条软缝，不硬切
	float is_bottom = smoothstep(split_y - split_feather, split_y + split_feather, UV.y);
	float m = max(m_char * (1.0 - is_bottom), m_stroke * is_bottom);
	m = max(m, m_studio);

	COLOR = vec4(c.rgb, c.a * ink * clamp(m, 0.0, 1.0));
}
