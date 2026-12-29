class_name WeatherLayer
extends Control
## 天象层（**程序化，全部不依赖 SVG/PNG 覆盖层**）
##   油雨 / 酸雨 / 永夜：GPUParticles2D 斜向下落的细长雨丝 + 屏幕底部渐积水色（着色器）
##   洪水：下半屏冷蓝渐变 + 缓慢波纹（着色器 UV 波浪），无雨丝以外的贴图
##   晴：无层
## 剧本节点用 weather 字段驱动："calm" / "oil_rain" / "acid_rain" / "eternal_night" / "flood" / "quake"。
## 参数口径与 docs/art/动效方案.md §10 一致（动效师调数值只改 PARAMS，不用碰逻辑）。

## 每种天象的参数（v2，2026-11-01 动效师调优）：
##   amount  粒子数（就是屏幕上同时在飞的雨丝条数）
##   speed   下落速度 px/s（**1280×720 设计空间**，1080p 窗口 ×1.5）
##   angle   偏离竖直的角度（度，正值向右斜）
##   stretch 雨丝视觉长度倍率（1.0 ≈ 48px 贴图原长）
##   width   雨丝粗细（贴图宽度 px：2=细针，3=中，4=油的那种黏稠柱）
##   lifetime 存活秒数（决定粒子在屏上走完多长一段路）
##   gravity 重力加速度（油雨要小，酸雨要大：重力一大就"砸"下去，不像油）
##   alpha   整体不透明度 / tint 雨丝颜色 / water 底部积水占比 / ripple 波纹幅度 / ripple_speed 波纹速度
const PARAMS := {
	"calm": {"amount": 0, "water": 0.0, "ripple": 0.0},
	"oil_rain": {
		# 慢、黏、拉丝：屏幕速度 ≈420px/s，主丝长 ≈130px + 末端滴头
		"amount": 110, "speed": 280.0, "angle": 7.0, "stretch": 1.35, "style": "thread",
		"lifetime": 3.2, "gravity": 90.0,
		"alpha": 0.40, "tint": Color(1.0, 0.72, 0.30),
		"water": 0.30, "ripple": 0.30, "ripple_speed": 0.45,
	},
	"acid_rain": {
		# 快、细、直、刺：屏幕速度 ≈1500px/s，丝长 ≈60px
		"amount": 420, "speed": 1000.0, "angle": 16.0, "stretch": 0.85, "style": "needle",
		"lifetime": 1.2, "gravity": 420.0,
		"alpha": 0.48, "tint": Color(0.62, 0.95, 0.70),
		"water": 0.14, "ripple": 0.40, "ripple_speed": 1.30,
	},
	"eternal_night": {
		# 几乎垂直的慢浮尘/细雨：屏幕速度 ≈120px/s，丝长 ≈24px
		"amount": 100, "speed": 80.0, "angle": 5.0, "stretch": 0.35, "style": "needle",
		"lifetime": 6.0, "gravity": 15.0,
		"alpha": 0.26, "tint": Color(0.55, 0.72, 1.0),
		"water": 0.06, "ripple": 0.15, "ripple_speed": 0.35,
	},
	"flood": {
		# 暴雨：密、快、中长，风把雨压低到 4°
		"amount": 480, "speed": 950.0, "angle": 4.0, "stretch": 1.15, "style": "needle",
		"lifetime": 1.1, "gravity": 380.0,
		"alpha": 0.42, "tint": Color(0.62, 0.86, 1.0),
		"water": 0.58, "ripple": 1.0, "ripple_speed": 1.0,
	},
	"quake": {"amount": 0, "water": 0.10, "ripple": 0.8, "ripple_speed": 1.6},
	# 雨停：雨没了，但还在从檐上滴几滴——比"什么都没有"更像刚停
	"rain_stop": {
		"amount": 14, "speed": 190.0, "angle": 3.0, "stretch": 1.0, "style": "thread",
		"lifetime": 3.0, "gravity": 120.0,
		"alpha": 0.28, "tint": Color(0.78, 0.86, 0.92),
		"water": 0.16, "ripple": 0.18, "ripple_speed": 0.5,
	},
}

const DEFAULT_INTENSITY := {
	"calm": 0.0,
	"oil_rain": 0.85,
	"acid_rain": 0.70,
	"eternal_night": 0.75,
	"flood": 0.95,
	"quake": 0.80,
	"rain_stop": 0.55,
}
const FADE_SECONDS := 0.6
const WATER_TINT := {
	"oil_rain": Color(0.42, 0.26, 0.08),
	"acid_rain": Color(0.10, 0.26, 0.14),
	"eternal_night": Color(0.05, 0.10, 0.24),
	"flood": Color(0.10, 0.26, 0.42),
	"quake": Color(0.08, 0.20, 0.30),
}

var mode := "calm"
var intensity := 0.0
## 「减少动效」：雨丝停（只留静态水色与暗角），水面波纹归零——不删层，但不再动
var _reduced := false

var _rain: GPUParticles2D
var _rain_mat: ParticleProcessMaterial
var _rain_style := ""
var _water: ColorRect
var _water_mat: ShaderMaterial
var _dark: ColorRect
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reduced = GameState.is_reduce_motion()
	_rng.randomize()
	_build_darkness()
	_build_water()
	_build_rain()


# ---------- 构建 ----------

func _build_darkness() -> void:
	_dark = ColorRect.new()
	_dark.name = "Darkness"
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.color = Color(0, 0, 0, 0)
	add_child(_dark)


## 底部积水 / 洪水：屏幕着色器（渐变面 + 缓慢波纹），无贴图
func _build_water() -> void:
	_water = ColorRect.new()
	_water.name = "WaterOverlay"
	_water.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_water_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float level : hint_range(0.0, 1.0) = 0.0;   // 水面高度（0=无水，1=满屏）
uniform float ripple : hint_range(0.0, 2.0) = 0.0;  // 波纹幅度
uniform float ripple_speed : hint_range(0.1, 3.0) = 1.0;  // 波纹速度（油雨要慢，洪水要快）
uniform vec4 tint : source_color = vec4(0.10, 0.26, 0.42, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.0; // 整体强度

void fragment() {
	// 水面线随 x 缓慢起伏，越往下越实
	float tt = TIME * ripple_speed;
	float wave = sin(UV.x * 22.0 + tt * 0.9) * 0.006 * ripple
	           + sin(UV.x * 9.0 - tt * 0.5) * 0.004 * ripple;
	float edge = 1.0 - level;
	float y = 1.0 - UV.y;
	float body = smoothstep(edge - 0.02, edge + 0.06, y + wave);
	// 水体内部两层极淡横纹，读作水面反光
	float lines = 0.04 * ripple * smoothstep(0.5, 1.0, sin(y * 120.0 - tt * 1.6));
	float a = clamp(body * (0.55 + lines), 0.0, 1.0) * strength;
	COLOR = vec4(tint.rgb, a);
}
"""
	_water_mat.shader = sh
	_water.material = _water_mat
	_water_mat.set_shader_parameter("level", 0.0)
	_water_mat.set_shader_parameter("strength", 0.0)
	add_child(_water)


## 雨丝：GPUParticles2D + 程序生成的细长条贴图（不占美术出图）
func _build_rain() -> void:
	_rain = GPUParticles2D.new()
	_rain.name = "Rain"
	_rain.texture = _rain_streak_texture("needle")
	_rain.amount = 1
	_rain.lifetime = 2.0
	_rain.preprocess = 2.0
	_rain.emitting = false
	_rain.local_coords = false
	_rain.position = Vector2(640, -40)
	_rain.modulate.a = 0.0
	_rain.amount_ratio = 0.0
	_rain_mat = ParticleProcessMaterial.new()
	_rain_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_mat.emission_box_extents = Vector3(760.0, 8.0, 0.0)
	_rain_mat.direction = Vector3(0.0, 1.0, 0.0)
	_rain_mat.spread = 2.0
	_rain_mat.gravity = Vector3(0.0, 220.0, 0.0)
	_rain_mat.initial_velocity_min = 420.0
	_rain_mat.initial_velocity_max = 560.0
	_rain_mat.scale_min = 0.8
	_rain_mat.scale_max = 1.25
	_rain_mat.particle_flag_align_y = true
	_rain.process_material = _rain_mat
	add_child(_rain)


## 程序化雨丝贴图。两种形态（形态靠贴图形状，长度靠 stretch，互不干扰）：
##   "needle" 细针：2px 宽、上下对称渐隐 —— 酸雨/暴雨/永夜，读作"抽下来的雨"
##   "thread" 油丝：10px 画布里 3px 的主丝 + 末端一颗 8px 的「滴头」——油雨专用，
##            没有滴头就只是一根金线，满幅看会变成"金色光束"，完全不像油
func _rain_streak_texture(style: String = "needle") -> Texture2D:
	if style == "thread":
		var w := 10
		var h := 64
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		var cx := (float(w) - 1.0) * 0.5
		for y in h:
			var t := float(y) / float(h - 1)
			# 主丝：尾端渐隐 → 中段 0.55
			var body := 0.55 if t >= 0.12 else lerpf(0.03, 0.55, t / 0.12)
			# 滴头：最后 22% 鼓成圆球
			var bulb := 0.0
			if t > 0.78:
				var c := clampf((t - 0.78) / 0.22, 0.0, 1.0)
				bulb = sqrt(maxf(0.0, 1.0 - pow((c - 0.50) / 0.62, 2.0)))
			var halfw := 1.4
			if bulb > 0.02:
				halfw = maxf(halfw, 1.4 + 2.8 * bulb)   # 滴头最宽 ≈ 4.2px（单边）
			for x in w:
				var d := absf(float(x) - cx)
				var edge := 1.0 - smoothstep(halfw * 0.55, halfw, d)
				var a := maxf(body, bulb) * edge
				img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
		return ImageTexture.create_from_image(img)
	# needle
	var img2 := Image.create(2, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		var t2 := float(y) / 47.0
		var a2 := sin(t2 * PI) * 0.9
		img2.set_pixel(0, y, Color(1, 1, 1, a2))
		img2.set_pixel(1, y, Color(1, 1, 1, a2))
	return ImageTexture.create_from_image(img2)


# ---------- 对外接口 ----------

func set_mode(new_mode: String, new_intensity: float = -1.0) -> void:
	var target_intensity := new_intensity
	if target_intensity < 0.0:
		target_intensity = float(DEFAULT_INTENSITY.get(new_mode, 0.6))
	var changed := new_mode != mode or absf(target_intensity - intensity) > 0.01
	if not changed:
		return
	mode = new_mode
	intensity = target_intensity
	_apply_params()
	_dark.color = _darkness_for(mode)
	if mode == "quake" and not _reduced:
		_shake(7.0, 0.5)


## 按数值调强度：油雨密度 / 洪水水位由生态量反推（0-100 → 0-1）
func set_intensity_from_stat(_stat_key: String, value: float) -> void:
	intensity = clampf(1.0 - value / 100.0, 0.0, 1.0)
	_apply_params()


## 把 PARAMS 里的一项写进粒子与着色器（强度统一乘 intensity）
func _apply_params() -> void:
	var p: Dictionary = PARAMS.get(mode, PARAMS["calm"])
	var amount := int(p.get("amount", 0))
	var alpha := float(p.get("alpha", 0.0)) * intensity
	# 形态（针 / 丝）靠贴图：换档时重建一次（很便宜，只在切天象时发生）
	var style := str(p.get("style", "needle"))
	if _rain_style != style:
		_rain.texture = _rain_streak_texture(style)
		_rain_style = style
	_rain.amount = maxi(amount, 1)
	_rain.amount_ratio = 1.0
	var life := maxf(0.4, float(p.get("lifetime", 2.0)))
	_rain.lifetime = life
	_rain.preprocess = life
	_rain.emitting = amount > 0 and intensity > 0.02 and not _reduced
	var tint: Color = p.get("tint", Color(1, 1, 1))
	_rain.self_modulate = Color(tint.r, tint.g, tint.b, 1.0)
	var fade := 0.01 if _reduced else FADE_SECONDS
	var tw := create_tween()
	tw.tween_property(_rain, "modulate:a", alpha, fade)
	# 角度：正值向右斜
	var angle := float(p.get("angle", 0.0))
	var dir := Vector2(sin(deg_to_rad(angle)), cos(deg_to_rad(angle)))
	_rain_mat.direction = Vector3(dir.x, dir.y, 0.0)
	_rain_mat.spread = 2.0 + angle * 0.05
	var speed := float(p.get("speed", 480.0))
	_rain_mat.initial_velocity_min = speed * 0.82
	_rain_mat.initial_velocity_max = speed * 1.15
	# 视觉长度：油雨拉长成"丝"，酸雨压成"针"
	var stretch := float(p.get("stretch", 1.0))
	_rain_mat.scale_min = stretch * 0.85
	_rain_mat.scale_max = stretch * 1.15
	# 重力：油雨几乎不加速（黏），酸雨/暴雨加速度大（砸）
	_rain_mat.gravity = Vector3(0.0, float(p.get("gravity", 220.0)), 0.0)
	# 底部积水 / 洪水
	var water := float(p.get("water", 0.0)) * intensity
	var tint_water: Color = WATER_TINT.get(mode, Color(0.10, 0.26, 0.42))
	_water_mat.set_shader_parameter("tint", tint_water)
	_water_mat.set_shader_parameter("ripple", 0.0 if _reduced else float(p.get("ripple", 0.0)))
	_water_mat.set_shader_parameter("ripple_speed", 0.3 if _reduced else float(p.get("ripple_speed", 1.0)))
	var tw_water := create_tween()
	tw_water.set_parallel(true)
	tw_water.tween_method(func(v: float) -> void: _water_mat.set_shader_parameter("level", v),
		float(_water_mat.get_shader_parameter("level")), clampf(water, 0.0, 0.92), fade)
	tw_water.tween_method(func(v: float) -> void: _water_mat.set_shader_parameter("strength", v),
		float(_water_mat.get_shader_parameter("strength")), clampf(water * 1.6, 0.0, 1.0), fade)


func _darkness_for(state_mode: String) -> Color:
	match state_mode:
		"eternal_night":
			return Color(0.01, 0.02, 0.08, 0.5)
		"oil_rain":
			return Color(0.20, 0.12, 0.05, 0.12)
		"flood":
			return Color(0.02, 0.10, 0.18, 0.18)
		"acid_rain":
			return Color(0.08, 0.14, 0.09, 0.16)
		_:
			return Color(0, 0, 0, 0)


func _shake(strength: float, duration: float) -> void:
	var tw := create_tween()
	var steps := int(duration / 0.05)
	for i in steps:
		var offset := Vector2(_rng.randf_range(-strength, strength), _rng.randf_range(-strength, strength))
		tw.tween_property(self, "position", offset, 0.05)
	tw.tween_property(self, "position", Vector2.ZERO, 0.08)
