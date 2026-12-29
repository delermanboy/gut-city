shader_type canvas_item;
// 宣传片调色预设 shader（视频师）
// 一套 shader 覆盖全片统一调色 + 单镜特调，参数全部由 promo_cut.gd 的 GRADE 表写入。
// 纪律：只做曝光/对比/饱和/色偏/斜向光带，不做暗角、不做发光、不改构图。

uniform float brightness : hint_range(0.5, 1.6) = 1.0;
uniform float contrast : hint_range(0.6, 1.4) = 1.0;
uniform float saturation : hint_range(0.0, 1.6) = 1.0;
uniform float lift : hint_range(-0.2, 0.2) = 0.0;
uniform vec3 tint = vec3(1.0, 1.0, 1.0);

// 斜向光带（只给 S01 用：沿城墙走向的一道冷青光，让人一眼认出这是墙）
uniform float band_strength : hint_range(0.0, 0.6) = 0.0;
uniform float band_angle = 35.0;      // 度，0=水平向右
uniform float band_center = 0.0;      // -0.5..0.5，沿法向的偏移
uniform float band_width = 0.14;      // 软边宽度（UV 单位）
uniform vec3 band_color = vec3(0.36, 0.83, 1.0);

// 压暗（视频师）：声明句压到城景上时用，最后一步整幅乘算。
// 为什么不用 CanvasItem.modulate：本 shader 直接写 COLOR，会把 modulate 乘掉的顶点色覆盖掉，
// 实测挂上材质后 modulate 完全不生效（踩过）。也不要用 brightness 压——它带 hint_range(0.5,1.6)。
uniform float dim : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	c = (c - 0.5) * contrast + 0.5;
	c *= brightness;
	c += lift;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, saturation);
	c *= tint;

	if (band_strength > 0.001) {
		float a = radians(band_angle);
		vec2 dir = vec2(cos(a), sin(a));
		float d = dot(UV - vec2(0.5, 0.5), dir);
		float band = 1.0 - smoothstep(0.0, band_width, abs(d - band_center));
		c += band_color * band * band_strength;
	}
	COLOR = vec4(clamp(c * dim, vec3(0.0), vec3(1.0)), 1.0);
}
