shader_type canvas_item;
// 全屏后处理：暗角 / 颗粒 / 轻微色差 / 对比饱和 / 冷暖分级
// 用法：CanvasLayer(layer=100) -> ColorRect(全屏, mouse_filter=IGNORE) -> ShaderMaterial

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float vignette_strength : hint_range(0.0, 1.5) = 0.85;
uniform float vignette_start : hint_range(0.0, 1.5) = 0.35;
uniform float grain_strength : hint_range(0.0, 0.12) = 0.028;
uniform float aberration : hint_range(0.0, 0.01) = 0.0012;
uniform float contrast : hint_range(0.5, 2.0) = 1.07;
uniform float saturation : hint_range(0.0, 2.0) = 1.05;
uniform float lift : hint_range(-0.2, 0.2) = 0.006;
uniform vec3 tint_shadow : source_color = vec3(0.02, 0.06, 0.10);
uniform float tint_amount : hint_range(0.0, 0.6) = 0.12;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - vec2(0.5);
	float r2 = dot(d, d);

	vec2 off = d * aberration * (0.6 + r2 * 3.5);
	vec3 col;
	col.r = texture(screen_texture, uv + off).r;
	col.g = texture(screen_texture, uv).g;
	col.b = texture(screen_texture, uv - off).b;

	// 对比 / 提亮
	col = (col - 0.5) * contrast + 0.5 + lift;

	// 饱和度
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, saturation);

	// 阴影染色（统一冷调）
	float shadow_mask = 1.0 - smoothstep(0.0, 0.65, lum);
	col = mix(col, tint_shadow, shadow_mask * tint_amount);

	// 暗角
	float v = smoothstep(vignette_start + 0.75, vignette_start, length(d) * 1.32);
	col *= mix(1.0, v, vignette_strength);

	// 颗粒
	float g = hash(uv * vec2(1920.0, 1080.0) + fract(TIME) * 97.0) - 0.5;
	col += g * grain_strength;

	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
