shader_type canvas_item;
// 菌体材质：边缘光 + 有机噪声 + 呼吸感，把扁平 SVG 立绘变成"活的生物"
// 用法：给 Sprite2D/TextureRect 建 ShaderMaterial，载入本文件。

uniform vec4 rim_color : source_color = vec4(0.72, 0.90, 0.18, 1.0);
uniform float rim_strength : hint_range(0.0, 3.0) = 1.15;
uniform float rim_width : hint_range(0.001, 0.02) = 0.006;
uniform float noise_amount : hint_range(0.0, 0.3) = 0.05;
uniform float glow_amount : hint_range(0.0, 1.0) = 0.18;
uniform float time_scale : hint_range(0.0, 3.0) = 0.6;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	vec4 tex = texture(TEXTURE, uv);
	float a = tex.a;

	// 边缘：中心 alpha 减去四邻域 alpha
	vec2 o = vec2(rim_width, rim_width);
	float around = (
		texture(TEXTURE, uv + vec2(o.x, 0.0)).a +
		texture(TEXTURE, uv - vec2(o.x, 0.0)).a +
		texture(TEXTURE, uv + vec2(0.0, o.y)).a +
		texture(TEXTURE, uv - vec2(0.0, o.y)).a
	) * 0.25;
	float edge = clamp((a - around) * 3.0, 0.0, 1.0);

	// 缓慢流动的有机噪声
	float n = noise(uv * 26.0 + vec2(TIME * time_scale, TIME * time_scale * 0.6));
	vec3 col = tex.rgb * (1.0 + (n - 0.5) * noise_amount);
	col += rim_color.rgb * edge * rim_strength;
	col += rim_color.rgb * glow_amount * a * 0.25;

	COLOR = vec4(col, a);
}
