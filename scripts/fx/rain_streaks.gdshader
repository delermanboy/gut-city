// 开场·窗玻璃雨痕高光（动效师 11-01）
// 用途：序章夜景只有窗口一处光源，左侧三分之一纯黑、"黑得住但黑得空"。
//       这道叠加层在**已经有光的玻璃上**画几道缓慢下滑的雨痕，把视线从黑里领出来；
//       不加灯、不加泛光，纯黑区一律不出（用屏幕亮度做遮罩）。
// 判据：全屏差分里，纯黑区（灰阶 <12）像素改动必须为 0；亮区（灰阶 >40）改动 ≤3%。
shader_type canvas_item;
render_mode blend_add, unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// 雨痕色调：偏冷的窗光白，不用暖色（暖色会被读成灯）
uniform vec3 tint = vec3(0.80, 0.87, 1.0);
// 强度：0.55 时亮区亮度约 +6~9/255（"一点点反差"，不是加光）
uniform float strength = 0.55;
// 下滑速度（屏幕高/秒的倍数）
uniform float speed = 0.055;
// 全屏分成多少条候选水痕列
uniform float columns = 34.0;
// 有雨痕的列占比（0.38 → 约 38%）
uniform float coverage = 0.38;
// 亮度遮罩起止：低于 low 完全不出，高于 high 全强度
uniform float lum_low = 0.05;
uniform float lum_high = 0.22;

void fragment() {
	vec4 scr = texture(screen_tex, SCREEN_UV);
	float lum = dot(scr.rgb, vec3(0.299, 0.587, 0.114));
	float mask = smoothstep(lum_low, lum_high, lum);

	float col = SCREEN_UV.x * columns;
	float id = floor(col);
	float rnd = fract(sin(id * 127.1 + 3.7) * 43758.5453);
	float on = step(1.0 - coverage, rnd);

	// 每列一条细水痕，宽度和起点都由列随机数决定（同一帧可复现）
	float cx = fract(col) - 0.5 + (rnd - 0.5) * 0.3;
	float width = mix(0.10, 0.26, fract(rnd * 7.13));
	float line = smoothstep(width, width * 0.22, abs(cx));

	// 纵向：头亮尾淡的一小段，沿 Y 缓慢下滑并循环
	float t = fract(SCREEN_UV.y - TIME * speed * mix(0.6, 1.6, rnd) + rnd * 5.0);
	float head = smoothstep(0.0, 0.05, t) * smoothstep(0.40, 0.0, t);

	float a = line * on * head * mask * strength;
	COLOR = vec4(tint * a, a);
}
