// 《菌邻城下》启动演出 · 墨迹字标逐字洇开
// 素材 branding/title_logo_clean_v1.png（Chief 11-01 重出：无灰影、笔锋连续、无裂）
//   1536x864，无 alpha，深底亮墨；墨迹 bbox x 184..1372 / y 204..668，宽高比 2.560。
// 四字分界实测（列密度剖面）：0.11979 / 0.32115 / 0.51440 / 0.74890 / 0.89323

shader_type canvas_item;

uniform float reveal : hint_range(0.0, 4.0) = 0.0;   // 0..4，整数=已完成的字数
uniform float feather_w : hint_range(0.0, 0.6) = 0.22; // 洇开边缘宽度（相对字宽）
uniform float luma_low : hint_range(0.0, 1.0) = 0.30;
uniform float luma_high : hint_range(0.0, 1.0) = 0.62;
uniform float soften : hint_range(0.0, 1.0) = 0.0;    // 0=原墨色 1=压暗（未用，留给合入后调）

void fragment() {
	vec4 c = texture(TEXTURE, UV);

	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float ink = smoothstep(luma_low, luma_high, l);

	float b0 = 0.11979;
	float b1 = 0.32115;
	float b2 = 0.51440;
	float b3 = 0.74890;
	float b4 = 0.89323;

	int idx = 0;
	float c0 = b0;
	float c1 = b1;
	if (UV.x >= b1) { idx = 1; c0 = b1; c1 = b2; }
	if (UV.x >= b2) { idx = 2; c0 = b2; c1 = b3; }
	if (UV.x >= b3) { idx = 3; c0 = b3; c1 = b4; }

	float key = clamp((UV.x - c0) / max(c1 - c0, 0.0001), 0.0, 1.0);
	float t = clamp(reveal - float(idx), 0.0, 1.0);
	float mask = 1.0 - smoothstep(t - feather_w, t, key);

	vec3 rgb = mix(c.rgb, c.rgb * 0.86, soften);
	COLOR = vec4(rgb, ink * mask * c.a);
}
