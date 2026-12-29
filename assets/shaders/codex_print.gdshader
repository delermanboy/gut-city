shader_type canvas_item;
// 图鉴标本照片「印制处理」：暖色双色调（美术 16:2x 定的方案，替代原来的 gain/saturation/contrast）。
//
// 为什么不用「提亮 + 压饱和 + 对比」：深蓝图提亮只会变成「灰蓝」，
// 色相还在，所以怎么调都像贴纸（用户原话）。双色调把色相整个换掉，
// 只留亮度去做墨/纸两级的渐变，才像印在册子上的照片。
//
// 链路：亮度 → 压黑位/白位 → 中间调 gamma → mix(墨色, 纸色) → 6% 原色回魂 → 极轻 gain 收尾。
// 装裱框、纸面接触阴影仍是独立贴图节点，不在这条链路里。
uniform vec3 ink_color = vec3(0.141, 0.102, 0.071);    // #241A12
uniform vec3 paper_color = vec3(0.945, 0.886, 0.776);  // #F1E2C6
uniform float black_point : hint_range(0.0, 0.5) = 0.10;
uniform float white_point : hint_range(0.5, 1.0) = 0.92;
uniform float gamma_lift : hint_range(0.5, 2.0) = 0.95;
uniform float chroma_mix : hint_range(0.0, 0.30) = 0.06;
uniform float gain : hint_range(0.5, 1.5) = 1.0;

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	float l = dot(src.rgb, vec3(0.299, 0.587, 0.114));
	float l1 = clamp((l - black_point) / max(white_point - black_point, 0.001), 0.0, 1.0);
	float l2 = pow(l1, gamma_lift);
	vec3 col = mix(ink_color, paper_color, l2);
	col = mix(col, src.rgb, chroma_mix);
	col = clamp(col * gain, vec3(0.0), vec3(1.0));
	// 这里**不能**再乘 COLOR：canvas_item 的 COLOR 进 fragment 时已经是「贴图颜色 × modulate」，
	// 乘上去等于把原图的深蓝夜景又贴回来一遍——双色调算了半天，屏幕上是「墨色 × 深蓝」，
	// 照样是贴纸。只保留 alpha 相乘，颜色完全由 col 决定。
	COLOR = vec4(col, src.a * COLOR.a);
}
