// 景深呼吸：焦点从 0 到 18px 的柔焦推进（宣传片运镜包用）
// 9 抽样高斯近似，开销低；GL Compatibility 可用。

shader_type canvas_item;

uniform float radius_px : hint_range(0.0, 32.0) = 0.0;
uniform vec2 tex_size = vec2(1920.0, 1080.0);

void fragment() {
	if (radius_px < 0.5) {
		COLOR = texture(TEXTURE, UV);
	} else {
		vec2 d = vec2(radius_px / tex_size.x, radius_px / tex_size.y);
		vec4 sum = texture(TEXTURE, UV) * 0.20;
		sum += texture(TEXTURE, UV + vec2( d.x, 0.0)) * 0.12;
		sum += texture(TEXTURE, UV + vec2(-d.x, 0.0)) * 0.12;
		sum += texture(TEXTURE, UV + vec2(0.0,  d.y)) * 0.12;
		sum += texture(TEXTURE, UV + vec2(0.0, -d.y)) * 0.12;
		sum += texture(TEXTURE, UV + vec2( d.x,  d.y) * 0.72) * 0.08;
		sum += texture(TEXTURE, UV + vec2(-d.x,  d.y) * 0.72) * 0.08;
		sum += texture(TEXTURE, UV + vec2( d.x, -d.y) * 0.72) * 0.08;
		sum += texture(TEXTURE, UV + vec2(-d.x, -d.y) * 0.72) * 0.08;
		COLOR = vec4(sum.rgb, texture(TEXTURE, UV).a);
	}
}
