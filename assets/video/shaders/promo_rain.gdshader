shader_type canvas_item;
// 宣传片叠加层 1/3：雨丝层（视频师）
// 全程序生成，不依赖任何贴图。纵向雨丝 + 轻微斜切 + 分列随机相位，
// 分列密度靠 hash 稀疏化，避免整屏均匀噪点那种「电视雪花」感。

uniform float intensity : hint_range(0.0, 1.0) = 0.18;
uniform float speed = 1.0;
uniform float slant = 0.14;          // 斜切量（UV）
uniform float cols = 240.0;          // 横向列数
uniform float rows = 2.1;            // 纵向重复次数
uniform float streak = 0.22;         // 单条长度占比
uniform float sparse_at = 0.74;      // 大于此值的列不画（越大越密）
uniform vec3 tint = vec3(0.78, 0.90, 1.0);
// 时间由脚本按帧号写入（不用 TIME：--write-movie 固定帧率下要保证逐帧可复现）
uniform float time_s = 0.0;

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	uv.x += uv.y * slant;

	float col = floor(uv.x * cols);
	float r1 = hash1(col);

	float on = step(r1, sparse_at);

	float phase = time_s * speed * (0.65 + r1 * 0.9) + r1 * 11.0;
	float t = fract(uv.y * rows + phase);

	// 三角头：端点细、头亮
	float head = 1.0 - abs(t * 2.0 - 1.0);
	float a = smoothstep(1.0 - streak, 1.0, head);

	// 每列亮度不同，避免机械感
	a *= 0.45 + 0.55 * hash1(col + 3.7);
	a *= on;

	// 上下各留一点淡出，别在画幅边缘硬切
	a *= smoothstep(0.0, 0.06, UV.y) * (1.0 - smoothstep(0.94, 1.0, UV.y));

	COLOR = vec4(tint, a * intensity);
}
