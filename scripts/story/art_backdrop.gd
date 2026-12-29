class_name ArtBackdrop
extends Control
## 全屏插画层：按场景交叉淡入 + 缓慢视差（Ken Burns），缺图时自动退回渐变背景。

const SCENE_TEXTURES := {
	"micro_city": "res://assets/art/bg/micro_calm_gpt_v1.png",
	"micro_wall": "res://assets/art/bg/wall_macro.png",          # 艺术到货：菌壁微距（原先是 city 图占位）
	"micro_river": "res://assets/art/bg/micro_calm_gpt_v1.png",
	"micro_deep": "res://assets/art/bg/micro_calm_gpt_v1.png",
	"micro_ferment": "res://assets/art/bg/micro_calm_gpt_v1.png",
	"micro_plaza": "res://assets/art/bg/micro_plaza.png",        # 艺术到货：菌城广场（原先是 city 图占位）
	"micro_bridge": "res://assets/art/bg/micro_calm_gpt_v1.png",
	"title": "res://assets/art/branding/wip_cover_16x9_v2.png",
	"human_world": "res://assets/art/bg/prologue_night_silhouette_v3.png",
	"ending_recall": "res://assets/art/bg/prologue_night_silhouette_v3.png",
	"default_micro": "res://assets/art/bg/micro_calm_gpt_v1.png",
	"default_reality": "res://assets/art/bg/prologue_night_silhouette_v3.png",
}
## 天象专用底图（美术已出）：切天象时优先换这张，查不到就沿用场景图。
const WEATHER_TEXTURES := {
	"oil_rain": "res://assets/art/bg/micro_oil_rain.png",
	"rain_stop": "res://assets/art/bg/micro_stop.png",
}
const FADE_SECONDS := 0.55

var _layers: Array[TextureRect] = []
var _current_path := ""
var _front := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 2:
		var layer := TextureRect.new()
		layer.name = "Art%d" % i
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.modulate.a = 0.0
		add_child(layer)
		_layers.append(layer)
	resized.connect(_on_resized)


func _on_resized() -> void:
	for layer in _layers:
		layer.pivot_offset = size * 0.5


## 切场景：scene_id 优先查表，查不到按 side 走默认图
## 注意：双层交叉淡入必须「新图淡入 + 旧图淡出」同时做，并把新图提到最上层；
## 只淡入不淡出时，第二次切换的新图会被 α=1 的旧图挡住（实测「墙/广场」切到一半还是旧图）。
## instant = true：不淡入、不启 Ken Burns。给过场场景用（它自己带镜头，
## 内部再叠一层 Ken Burns 会双重运动，而且第 0 帧对不上原画）。
func show_scene(scene_id: String, side: String, weather_mode: String = "", instant: bool = false) -> void:
	var path := ""
	# 天象派生底图优先（只登记同机位的那几张，见 WEATHER_TEXTURES）
	if weather_mode != "" and WEATHER_TEXTURES.has(weather_mode):
		path = str(WEATHER_TEXTURES[weather_mode])
	if path == "":
		path = str(SCENE_TEXTURES.get(scene_id, ""))
	if path == "":
		path = str(SCENE_TEXTURES["default_reality" if side == "reality" else "default_micro"])
	show_texture(path, instant)


## 直接按纹理路径换图：过场要贴场景表里没有的底图（结局图 ch1_end / ch3_* 等）。
func show_texture(path: String, instant: bool = false) -> void:
	if path == _current_path:
		return
	if not ResourceLoader.exists(path):
		return
	var tex := load(path) as Texture2D
	if tex == null:
		return
	var had_prev := _current_path != ""
	_current_path = path
	var next_idx := 1 - _front
	var incoming: TextureRect = _layers[next_idx]
	var outgoing: TextureRect = _layers[_front]
	incoming.texture = tex
	incoming.scale = Vector2(1.0, 1.0)
	move_child(incoming, get_child_count() - 1)   # 新图永远在上层
	_front = next_idx
	if instant:
		incoming.modulate.a = 1.0
		outgoing.modulate.a = 0.0
		return
	incoming.modulate.a = 0.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(incoming, "modulate:a", 1.0, FADE_SECONDS)
	if had_prev:
		tw.tween_property(outgoing, "modulate:a", 0.0, FADE_SECONDS)
	await tw.finished
	outgoing.modulate.a = 0.0
	_start_ken_burns(incoming)


func _start_ken_burns(layer: TextureRect) -> void:
	var tw := create_tween().set_loops()
	tw.tween_property(layer, "scale", Vector2(1.06, 1.06), 16.0).from(Vector2(1.0, 1.0))
	tw.tween_property(layer, "scale", Vector2(1.0, 1.0), 16.0)
