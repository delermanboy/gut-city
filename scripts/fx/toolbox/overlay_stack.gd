class_name OverlayStack
extends Control
## 宣传片叠加层三件套（雨丝 / 体积雾 / 胶片颗粒）+ 光晕扫过 —— **只给成片，游戏内不要用**
##
## 游戏内已有全局 PostProcess 与 WeatherLayer，叠这套会双重暗角 + 二次采样发糊
## （见 `docs/art/宣传片-动效与字排工具箱-v1.md` §5 分工表）。
##
## 参数全部走文档 §3 的定值，换片只改导出变量，不改 shader：
##   雨丝  promo_rain：intensity 0.13 / slant 0.18 / cols 520 / streak 0.16
##   体积雾 promo_fog ：intensity 0.22↔0.34 / tint (0.60,0.78,0.90) / scale 2.4
##   颗粒  promo_film：grain_amt 0.08 / vignette 0.30 / ca_px 0
##   光晕  每 6s 一次、0.8s 走完、屏上 ≤12%（见 flare_sweep.gd）
##
## 两层视差：**前景 1.6× / 背景 0.4×**。这里的视差是「时间缩放」——
## 前景层的 time_s 走 1.6 倍、背景走 0.4 倍，于是同一套噪声/雨丝在两层的移动速度不同，
## 合成后就有纵深；不是把同一张图平移（那样两层的纹理是同一份，会看出重影）。
##
## 用法：
##   var ov := OverlayStack.new(); add_child(ov)
##   ov.apply(t)                 # 逐帧 seek（录制/剪辑对齐）
##   ov.play()                   # 或自己按 delta 推进
##   ov.set_enabled("rain", false)   # 单独关层
##   ov.film_visible = true          # 最顶层后处理（采样屏幕纹理，必须最后添加）

const SH_RAIN := "res://assets/video/shaders/promo_rain.gdshader"
const SH_FOG := "res://assets/video/shaders/promo_fog.gdshader"
const SH_FILM := "res://assets/video/shaders/promo_film.gdshader"

const PARALLAX_BG := 0.4
const PARALLAX_FG := 1.6

# ---- 雨丝 ----
@export var rain_intensity := 0.13
@export var rain_slant := 0.18
@export var rain_cols := 520.0
@export var rain_streak := 0.16
@export var rain_speed := 1.0
@export var rain_rows := 2.1
@export var rain_sparse_at := 0.74
@export var rain_tint := Color(0.78, 0.90, 1.0)

# ---- 体积雾（intensity 在 [fog_min, fog_max] 之间慢呼吸）----
@export var fog_min := 0.22
@export var fog_max := 0.34
@export var fog_breath_period := 12.0     # 呼吸周期（文档只给了区间，周期取 12s，慢于镜头运动）
@export var fog_tint := Color(0.60, 0.78, 0.90)
@export var fog_scale := 2.4
@export var fog_drift_x := 0.030
@export var fog_drift_y := 0.014
@export var fog_alpha_pow := 2.0

# ---- 胶片颗粒 + 后处理 ----
@export var grain_amt := 0.08             # 8%
@export var vignette := 0.30
@export var ca_px := 0.0
@export var film_visible := true
@export var flare_on := true

var _rain_bg: ColorRect
var _rain_fg: ColorRect
var _fog_bg: ColorRect
var _fog_fg: ColorRect
var _film: ColorRect
var _mats := {}
var _t := 0.0
var _playing := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	apply(_t)


func _process(delta: float) -> void:
	if not _playing:
		return
	_t += delta
	apply(_t)


func play() -> void:
	_playing = true


func stop() -> void:
	_playing = false


## 合成顺序：雾背景 → 雨背景 → 雾前景 → 雨前景 → 颗粒/暗角/光晕（最顶）
func _build() -> void:
	if _fog_bg != null:
		return
	_fog_bg = _make_layer(SH_FOG, "fog_bg")
	_rain_bg = _make_layer(SH_RAIN, "rain_bg")
	_fog_fg = _make_layer(SH_FOG, "fog_fg")
	_rain_fg = _make_layer(SH_RAIN, "rain_fg")
	_film = _make_layer(SH_FILM, "film")
	_film.visible = film_visible
	_push_params()


func _make_layer(shader_path: String, key: String) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0, 0, 0, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load(shader_path)
	r.material = m
	add_child(r)
	_mats[key] = m
	return r


func _push_params() -> void:
	for key in ["fog_bg", "fog_fg"]:
		var m: ShaderMaterial = _mats.get(key)
		if m == null:
			continue
		m.set_shader_parameter("tint", Vector3(fog_tint.r, fog_tint.g, fog_tint.b))
		m.set_shader_parameter("scale", fog_scale)
		m.set_shader_parameter("drift_x", fog_drift_x)
		m.set_shader_parameter("drift_y", fog_drift_y)
		m.set_shader_parameter("alpha_pow", fog_alpha_pow)
	for key in ["rain_bg", "rain_fg"]:
		var m: ShaderMaterial = _mats.get(key)
		if m == null:
			continue
		m.set_shader_parameter("intensity", rain_intensity)
		m.set_shader_parameter("slant", rain_slant)
		m.set_shader_parameter("cols", rain_cols)
		m.set_shader_parameter("streak", rain_streak)
		m.set_shader_parameter("speed", rain_speed)
		m.set_shader_parameter("rows", rain_rows)
		m.set_shader_parameter("sparse_at", rain_sparse_at)
		m.set_shader_parameter("tint", Vector3(rain_tint.r, rain_tint.g, rain_tint.b))
	var fm: ShaderMaterial = _mats.get("film")
	if fm != null:
		fm.set_shader_parameter("grain_amt", grain_amt)
		fm.set_shader_parameter("vignette", vignette)
		fm.set_shader_parameter("ca_px", ca_px)
		var r := get_viewport_rect().size
		fm.set_shader_parameter("res", Vector2(maxf(r.x, 1.0), maxf(r.y, 1.0)))


## 逐帧求值（纯函数，可任意 seek）
func apply(t: float) -> void:
	_t = t
	if _mats.is_empty():
		return
	# 雾的呼吸：intensity 在 fog_min..fog_max 之间（0.22↔0.34）
	var fb := 0.5 + 0.5 * sin(TAU * t / maxf(fog_breath_period, 0.001) - PI * 0.5)
	var fog_i: float = lerpf(fog_min, fog_max, fb)
	for key in ["fog_bg", "fog_fg"]:
		var m: ShaderMaterial = _mats.get(key)
		if m == null:
			continue
		var k: float = PARALLAX_BG if key == "fog_bg" else PARALLAX_FG
		m.set_shader_parameter("time_s", t * k)
		m.set_shader_parameter("intensity", fog_i)
	# 雨丝：两层只有速度不同
	for key in ["rain_bg", "rain_fg"]:
		var m2: ShaderMaterial = _mats.get(key)
		if m2 == null:
			continue
		var k2: float = PARALLAX_BG if key == "rain_bg" else PARALLAX_FG
		m2.set_shader_parameter("time_s", t * k2)
	# 最顶层：暗角 + 光晕 + 颗粒
	var fm: ShaderMaterial = _mats.get("film")
	if fm != null:
		fm.set_shader_parameter("time_s", t)
		if flare_on:
			var fa := FlareSweep.pos_amt(t)
			fm.set_shader_parameter("flare_pos", fa.x)
			fm.set_shader_parameter("flare_amt", fa.y)
		else:
			fm.set_shader_parameter("flare_pos", 2.0)
			fm.set_shader_parameter("flare_amt", 0.0)
		var r := get_viewport_rect().size
		fm.set_shader_parameter("res", Vector2(maxf(r.x, 1.0), maxf(r.y, 1.0)))


## 单独开关某一层：kind = rain / fog / grain
func set_enabled(kind: String, on: bool) -> void:
	match kind:
		"rain":
			if _rain_bg: _rain_bg.visible = on
			if _rain_fg: _rain_fg.visible = on
		"fog":
			if _fog_bg: _fog_bg.visible = on
			if _fog_fg: _fog_fg.visible = on
		"grain", "film":
			if _film: _film.visible = on
		_:
			push_warning("OverlayStack.set_enabled 未知层：%s" % kind)


## 自检：层数 / 两层视差系数 / 光晕读数（抓帧工具打印用）
func debug_report() -> String:
	var s := FlareSweep.selftest()
	return "layers=%d parallax(bg=%.1f,fg=%.1f) rain=%.2f fog=%.2f↔%.2f grain=%.2f flare_peak=%.3f 屏上=%.1f%% 占空比=%.2f" % [
		get_child_count(), PARALLAX_BG, PARALLAX_FG, rain_intensity, fog_min, fog_max,
		grain_amt, float(s["peak"]), float(s["screen_peak"]) * 100.0, float(s["active_ratio"])]
