// 游戏 logo 出场（毛笔「菌邻城下」）：笔锋从左往右扫入，不是整体缩放弹出
//
// 输入是已经抠好 alpha 的贴图（assets/video/derived/logo_title_alpha.png），
// 所以这里**不做抠图**，只做「怎么被写出来」：
//   1) 前沿 x 位置 + 竖向拉丝的起伏（刷毛的锯齿，不是一条直线推进）
//   2) 前沿一条湿边：刚扫过的墨是湿的，边上一道暖白微光
//   3) 前沿外侧一点点墨洇（ghost），墨在纸上会先洇开一线，再被写实
//   4) 字内部墨有厚薄：低频噪声让米白不是一块死色
//
// 注意：飞白来自贴图本身（美术那版已经带刷痕），这里**不再叠一次**，
// 否则两层噪声咬在一起会变成脏点。
shader_type canvas_item;
render_mode blend_mix;

uniform float sweep : hint_range(0.0, 1.0) = 0.0;    // 0=没开始 → 1=扫完
uniform float soft = 0.055;                          // 前沿羽化（UV.x）
uniform float ragged = 0.05;                         // 前沿竖向拉丝起伏
uniform float wet_glow : hint_range(0.0, 1.0) = 0.45; // 湿锋微光强度
uniform vec4 wet_color : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform float ink_var = 0.10;                        // 墨色浓淡（字内低频变化）
uniform float ghost = 0.12;                          // 前沿外侧墨洇（薄薄一线）
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0; // 整体透明度（淡出用）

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
	vec2 uv = UV;
	vec4 t = texture(TEXTURE, uv);

	// ---- 前沿：横向推进 + 竖向拉丝（刷毛方向竖直 → 噪声在 y 上高频） ----
	float fx = mix(-0.12, 1.12, sweep);
	float bristle = (fbm(vec2(uv.x * 4.5, uv.y * 30.0)) - 0.5) * ragged
		+ (fbm(vec2(uv.x * 2.0, uv.y * 9.0)) - 0.5) * ragged * 0.6;
	float edge = fx + bristle;
	float rev = smoothstep(edge + soft, edge - soft, uv.x);

	float a = t.a * rev;
	// 前沿外侧的墨洇：只用极淡的暖色雾（不是把字的形状整块搬过去）
	// —— 早先按字形整块抬 alpha 会读成「重影/投影」，不是一个字被写出来的感觉
	float halo = exp(-pow((uv.x - edge) / 0.055, 2.0));
	a = max(a, t.a * halo * ghost);

	// ---- 颜色：墨有厚薄 ----
	vec3 col = t.rgb * (1.0 + (fbm(uv * vec2(7.0, 3.2)) - 0.5) * ink_var * 2.0);

	// ---- 湿锋：前沿一条暖白微光（刚写上去的墨反光） ----
	float fb = exp(-pow((uv.x - edge) / (soft * 1.2), 2.0));
	col = mix(col, wet_color.rgb, fb * wet_glow * 0.55);
	col += wet_color.rgb * fb * wet_glow * 0.22;

	a *= alpha_mul;
	COLOR = vec4(col, clamp(a, 0.0, 1.0));
}
