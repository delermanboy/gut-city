// 公众号 logo 出场（炎途有光 · 圆形金属徽章）：「压落」不是淡入
//
// 素材是 `assets/branding/logo_yantu_clean_1024.png`（1024² RGBA，币缘 r=496 切干净），
// 所以这里**不做抠图、不做底板处理**——藏青环是设计本身。
// 旧版「墨洇前沿 + 纸纤维咬边」那套对金属币不成立，已删。
//
// 本 shader 负责三件（压落缩放、接触阴影由脚本做节点变换）：
//   1) 冲击环：币缘向外扩 1.00→1.55× 币径，0.28s，线宽 ~6px，α 0.40→0，金 #E8C878
//   2) 45° 扫光：**从左上扫到右下**，0.30s，带宽 ≈1/3 币径，峰值 +40%（Chief 11-01：
//      旧版 0.55s / +18% 几乎看不出来，等于没做）
//   3) 静置增亮：落定后**单调**缓升 0 → +0.02（旧版是 ±0.02 正弦呼吸，序列会亮→暗→亮）
shader_type canvas_item;
render_mode blend_mix;

uniform float fade : hint_range(0.0, 1.0) = 1.0;        // 整段淡出
uniform float coin_r = 0.48;                            // 币半径（UV，1024 图实测 0.48）
uniform float ring_k = 1.0;                             // 冲击环半径（币径倍数）
uniform float ring_alpha : hint_range(0.0, 1.0) = 0.0;  // 冲击环透明度
uniform float ring_w = 0.013;                           // 冲击环线宽（UV，≈6px @660 显示）
uniform vec4 ring_color : source_color = vec4(0.909, 0.784, 0.470, 1.0); // #E8C878

uniform float sweep_pos = -1.0;                         // 扫光位置（左上→右下对角投影，0..1）
uniform float sweep_amt : hint_range(0.0, 1.0) = 0.0;    // 扫光强度（峰值 0.40）
uniform float sweep_width = 0.11;                       // 扫光带宽（≈1/3 币径）

uniform float hold_glow = 0.0;                          // 静置增亮（0 → +0.02，单调）

void fragment() {
	vec2 uv = UV;
	vec4 t = texture(TEXTURE, uv);
	float d = length(uv - 0.5);
	float lum = max(t.r, max(t.g, t.b));

	// ---- 45° 扫光：左上 → 右下（p 沿 (1,1) 对角投影；旧版是左下→右上，方向反了） ----
	float p = (uv.x + uv.y) * 0.5;
	float band = exp(-pow((p - sweep_pos) / sweep_width, 2.0));
	vec3 col = t.rgb;
	// 金属上的扫光只提亮，且按币自身明暗加权 —— 平均提亮会把浮雕糊成白块
	col += vec3(1.0, 0.96, 0.86) * band * sweep_amt * (0.35 + 0.65 * lum);

	// ---- 静置增亮（单调） ----
	col *= 1.0 + hold_glow;

	// ---- 冲击环：币缘之外，靠 max(a, ring_a) 才看得见 ----
	float rr = ring_k * coin_r;
	float ring = exp(-pow((d - rr) / ring_w, 2.0));
	col = mix(col, ring_color.rgb, clamp(ring * ring_alpha, 0.0, 1.0));

	float a = t.a * fade;
	a = max(a, ring * ring_alpha * 0.92);
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), clamp(a, 0.0, 1.0));
}
