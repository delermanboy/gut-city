// 《菌邻城下》启动演出 · 徽章通用材质：圆形遮罩 + 亮度键控 + 横向扫光
// 两枚徽章共用本 shader，只靠 uniform 区分（炎途 Studio = 深底亮标；公众号 = 白底徽章）。
// 硬约束：不做整体提亮、不加 bloom；扫光只咬金色，加法上限由 sweep_gain 控制。

shader_type canvas_item;

// 圆形遮罩（裁掉素材的方角底）
uniform float radius : hint_range(0.0, 1.0) = 0.492;
uniform float edge_feather : hint_range(0.0, 0.1) = 0.012;

// 亮度键控：深底亮标时开，白底徽章时关
uniform bool luma_key = false;
uniform float key_low : hint_range(0.0, 1.0) = 0.10;
uniform float key_high : hint_range(0.0, 1.0) = 0.30;

// 横向扫光：sweep_x 为 UV 位置；sweep_w 为半宽（徽章自身 UV 比例）= 逻辑 px / 徽章显示尺寸
uniform float sweep_x = -2.0;
uniform float sweep_w : hint_range(0.01, 1.0) = 0.40;
uniform float sweep_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 sweep_tint : source_color = vec4(1.0, 0.86, 0.55, 1.0);
uniform float sweep_gain : hint_range(0.0, 0.7) = 0.58;
uniform float sweep_falloff : hint_range(1.0, 4.0) = 2.5;

void fragment() {
	vec4 c = texture(TEXTURE, UV);

	// 1) 圆遮罩（smoothstep 的 edge0 必须 < edge1；反向传参在 GLSL 里是未定义行为）
	float r = length(UV - vec2(0.5));
	float circle = 1.0 - smoothstep(radius - edge_feather, radius, r);
	float a = c.a * circle;

	// 2) 亮度键控（只吃深底，不动亮部）
	if (luma_key) {
		float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		a *= smoothstep(key_low, key_high, l);
	}

	// 3) 扫光：只咬金色（金边 / 金色分子 / 青色内环），不碰暗部
	float l2 = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float warm = clamp((c.r - c.b) * 2.2, 0.0, 1.0);
	float cool = clamp((c.g - c.r) * 2.5, 0.0, 1.0);
	float gold = smoothstep(0.35, 0.85, max(max(warm, cool * 0.6), l2 * 0.55));

	// 光带：中心最强、向外按 falloff 衰减
	float t_band = clamp(abs(UV.x - sweep_x) / max(sweep_w, 0.001), 0.0, 1.0);
	float band = pow(1.0 - t_band, sweep_falloff);

	vec3 rgb = c.rgb + sweep_tint.rgb * gold * band * sweep_strength * sweep_gain;
	COLOR = vec4(rgb, a);
}
