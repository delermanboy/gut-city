// 章节卡主标题特效（字形由引擎字体渲染进 SubViewport，本 shader 只做材质/特效，绝不画字）
//
// 输入纹理约定（两通道技巧，让描边和字芯能分别上色）：
//   SubViewport 透明底，Label 的 font_color = (1,0,0,1)、font_outline_color = (0,1,0,1)
//   → texture(TEXTURE).r  = 字芯覆盖率
//     texture(TEXTURE).g  = 描边环覆盖率（字芯盖住的地方被红色覆写）
//
// 风格差异全部走 uniform，换一章/换一版只改参数，不改 shader。
shader_type canvas_item;
render_mode blend_mix;

// ---- 基础色 ----
uniform vec4 fill_color : source_color = vec4(0.929, 0.910, 0.859, 1.0);
uniform vec4 outline_color : source_color = vec4(0.043, 0.078, 0.122, 1.0);
uniform vec4 glow_color : source_color = vec4(0.788, 0.525, 0.180, 1.0);
uniform float glow_strength = 0.45;      // 外发光强度（别过曝）
uniform float glow_radius = 26.0;        // 外发光半径（设计 px）
uniform float px_scale = 2.0;            // viewport 超采样倍率（把设计 px 换成纹理 px）

// ---- 质感层 ----
uniform float carve = 0.0;               // 刻痕（阴刻）：上沿压暗 + 下沿凿痕光 0..1
uniform float grain = 0.0;               // 颗粒/噪点遮罩 0..1
uniform float dry_brush = 0.0;           // 飞白（墨书）：边缘被噪声咬掉 0..1
uniform float char_burn = 0.0;           // 烙字焦边（木牌）0..1
uniform float bevel_light = 0.14;        // 凿痕光强度

// ---- 入场：笔锋横向扫过 ----
uniform float sweep = 1.0;               // 0=全遮 → 1=全露
uniform float sweep_soft = 0.10;         // 羽化（UV 比例）
uniform float sweep_edge_glow = 0.55;    // 扫过瞬间的边缘微光

// ---- 逐章特效 1：油雨（第一章）----
uniform float oil_reach = 0.0;           // 油膜下渗到字高的比例（0.55 = 渗到一半停住）
uniform vec4 oil_color : source_color = vec4(0.851, 0.561, 0.161, 1.0);
uniform float oil_strength = 0.9;
uniform float wet_glint = 0.0;           // 字底湿反光 0..1
uniform float ripple = 0.0;              // 涟漪强度 0..1
uniform float ripple_period = 2.5;       // 涟漪周期（秒）
uniform float time_s = 0.0;

// ---------------- 噪声 ----------------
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
		p *= 2.02;
		amp *= 0.5;
	}
	return v;
}

// 局部平均覆盖率：判断「这个像素离字边多远」，飞白/焦边只咬边缘
// （Godot 4 的 TEXTURE 只能在 fragment 里直接访问，函数要显式传 sampler）
float local_alpha(sampler2D tex, vec2 uv, float r) {
	float s = 0.0;
	s += texture(tex, uv + vec2(r, 0.0)).r + texture(tex, uv - vec2(r, 0.0)).r;
	s += texture(tex, uv + vec2(0.0, r)).r + texture(tex, uv - vec2(0.0, r)).r;
	s += texture(tex, uv + vec2(r, r)).r + texture(tex, uv - vec2(r, r)).r;
	s += texture(tex, uv + vec2(r, -r)).r + texture(tex, uv - vec2(r, -r)).r;
	return s * 0.125;
}

void fragment() {
	vec2 uv = UV;
	vec2 texel = TEXTURE_PIXEL_SIZE;

	float a_fill = texture(TEXTURE, uv).r;
	float a_ring_raw = texture(TEXTURE, uv).g;
	float a_ring = max(a_ring_raw - a_fill, 0.0);

	// ---- 字芯：底色的质感演变 ----
	vec3 fill = fill_color.rgb;

	// 阴刻：左上内壁压暗，右下内壁受光（字口凿痕光）
	if (carve > 0.001) {
		float dpx = 5.0 * px_scale;
		float f_ul = texture(TEXTURE, uv - vec2(dpx, dpx) * texel).r;
		float f_dr = texture(TEXTURE, uv + vec2(dpx, dpx) * texel).r;
		float dark = clamp(1.0 - f_ul, 0.0, 1.0);
		float lit = clamp(1.0 - f_dr, 0.0, 1.0);
		fill *= (1.0 - 0.70 * carve * dark);
		fill += vec3(1.0, 0.93, 0.78) * carve * lit * bevel_light;
	}

	// 墨书飞白：只在离边一拳之内用噪声咬掉，长条纹沿横向拉长（笔锋方向）
	if (dry_brush > 0.001) {
		float edge_softness = 1.0 - local_alpha(TEXTURE, uv, 6.0 * texel.x);
		float streak = fbm(vec2(uv.x * 38.0, uv.y * 3.2) + 7.0);
		a_fill *= 1.0 - dry_brush * smoothstep(0.46, 0.78, streak) * edge_softness;
	}

	// ---- 逐章特效：油膜下渗（第一章）----
	// 关键是「膜」不是「换色」：油要像一层湿的透明膜盖在字上 —— 保留字本身的明暗结构，
	// 只把上半段往琥珀偏、加一层油面反光，下沿留一道暗缝 + 湿亮边。否则上下两半
	// 各自像一个完整的字，读起来像两个词叠在一起。
	float oil = 0.0;
	float oil_front = -1.0;
	float oil_wob = 0.0;
	if (oil_reach > 0.001) {
		oil_wob = (fbm(vec2(uv.x * 4.2, 3.7)) - 0.5) * 0.14 + (fbm(vec2(uv.x * 11.0, 9.1)) - 0.5) * 0.05;
		oil_front = oil_reach;
		float front = oil_front + oil_wob;
		oil = smoothstep(front + 0.075, front - 0.075, uv.y) * oil_strength;   // 上方=1
		// 暖色相乘：整体往琥珀偏，但明暗结构（刻痕、凿痕光）全部保留
		vec3 tint = mix(vec3(1.0), oil_color.rgb * 1.42, oil * 0.80);
		fill *= tint;
		// 加法高光：深色烙字上，乘法怎么调都看不出油，只有加法能把它「提亮成湿的」
		fill += oil_color.rgb * oil * 0.20;
		// 膜内竖向拉长的油面反光
		float gloss = smoothstep(0.58, 0.95, fbm(vec2(uv.x * 8.0, uv.y * 3.0))) * oil;
		fill += vec3(1.0, 0.94, 0.80) * gloss * 0.20 * max(wet_glint, 0.25);
		// 前沿：先一道暗缝，再一道细湿亮边（液体停在半路的边界）
		float seam = exp(-pow((uv.y - front - 0.020) / 0.012, 2.0));
		fill *= 1.0 - 0.30 * seam * oil_strength;
		float band = exp(-pow((uv.y - front) / 0.010, 2.0));
		fill += vec3(1.0, 0.90, 0.66) * band * (0.17 + wet_glint * 0.14);
	}

	// 字底湿反光：油膜前沿下方一点点，竖向拉长的高光（轻）
	if (wet_glint > 0.001) {
		float y0 = (oil_reach > 0.001) ? oil_reach : 0.86;
		float wet = exp(-pow((uv.y - y0 - 0.05) / 0.035, 2.0));
		float streak = smoothstep(0.66, 0.97, fbm(vec2(uv.x * 22.0, uv.y * 4.0)));
		fill += vec3(1.0, 0.94, 0.80) * wet * streak * wet_glint * 0.22;
	}

	// ---- 笔锋扫过遮罩 ----
	float s_edge = mix(-0.25, 1.25, sweep);
	float reveal = smoothstep(s_edge, s_edge - sweep_soft, uv.x);
	float rim = exp(-pow((uv.x - s_edge) / (sweep_soft * 0.55), 2.0)) * sweep_edge_glow;

	// ---- 合成 ----
	vec3 col = fill;
	col = mix(col, outline_color.rgb, 0.0);        // 描边另行叠加
	float a = a_fill;

	// 描边环
	vec3 ring_col = outline_color.rgb;
	if (char_burn > 0.001) {   // 烙字：焦边往琥珀偏，边缘更暖
		ring_col = mix(ring_col, vec3(0.62, 0.34, 0.12), 0.72 * char_burn);
	}
	// 油膜也盖过描边（不然油只在字芯里，画面上看得到一条「环形的干边」）
	if (oil > 0.001) {
		ring_col = mix(ring_col, ring_col * oil_color.rgb * 1.9, clamp(oil, 0.0, 1.0) * 0.62);
	}
	// 外发光：环外一圈低强度琥珀
	vec3 glow_add = vec3(0.0);
	if (glow_strength > 0.001) {
		float gr = glow_radius * px_scale * texel.x;
		float g = 0.0;
		for (int i = 0; i < 8; i++) {
			float ang = float(i) * 0.7853982;
			vec2 dir = vec2(cos(ang), sin(ang));
			g += max(texture(TEXTURE, uv + dir * gr).g, texture(TEXTURE, uv + dir * gr * 0.55).g);
		}
		g = g / 8.0;
		g *= 1.0 - clamp(a_ring + a_fill, 0.0, 1.0);
		glow_add = glow_color.rgb * g * glow_strength;
	}

	// 颗粒：让字芯不是一块死色
	if (grain > 0.001) {
		float n = fbm(uv * vec2(220.0, 220.0));
		col *= 1.0 - grain * 0.45 * (n - 0.5);
	}

	// 描边盖在字芯之上（描边是外扩环，重叠区让字芯优先）
	col = mix(col, ring_col, clamp(a_ring * 1.35, 0.0, 1.0) * (1.0 - a_fill * 0.65));
	a = max(a, a_ring * 0.98);

	// 扫过来的瞬间边缘微光
	col += glow_color.rgb * rim * 0.9;

	col += glow_add;

	// 涟漪：字周一圈极慢扩散（只落在字形附近，不糊整屏）
	if (ripple > 0.001) {
		float phase = fract(time_s / ripple_period);
		vec2 c = vec2(0.5, 0.62);
		float d = length((uv - c) * vec2(1.0, 1.9));
		float r0 = phase * 0.75;
		float ring = exp(-pow((d - r0) / 0.022, 2.0)) * (1.0 - phase);
		float near_text = clamp(local_alpha(TEXTURE, uv, 14.0 * texel.x) + 0.25, 0.0, 1.0);
		col += oil_color.rgb * ring * near_text * ripple * 0.22;
		a = max(a, ring * near_text * ripple * 0.28);
	}

	// 扫过遮罩
	a *= reveal;
	col = mix(col, glow_color.rgb, rim * 0.35);

	COLOR = vec4(col, a);
}
