class_name PropLayer
extends Control
## 场景道具层：按天象显示/隐藏可动道具（粮船横漂、糖浆漫街、雨停补丁、残片闪）。
## 素材缺失时自动跳过，不阻塞场景。

const PROPS := {
	# 旧矢量道具（prop_*.svg）已全部作废：AI 生图自 11-01 起是唯一美术来源。
	# 道具层暂时留空（story.gd 已把 props 置 null），等新 PNG 到位再按 {path, position, size} 填回来，
	# 不再引用任何 .svg，避免旧资产混进成品。
}

var _nodes: Dictionary = {}
var _tweens: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for key in PROPS.keys():
		var cfg: Dictionary = PROPS[key]
		var path := str(cfg["path"])
		if not ResourceLoader.exists(path):
			continue
		var node := TextureRect.new()
		node.name = "Prop_%s" % key
		node.texture = load(path)
		node.position = cfg["position"]
		node.size = cfg["size"]
		node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.modulate.a = 0.0
		node.visible = false
		add_child(node)
		_nodes[key] = node


func apply_weather(mode: String) -> void:
	match mode:
		"calm":
			_set_visible("grainboat", true)
			_drift("grainboat", 70.0, 9.0)
			_set_visible("syrup", false)
			_set_visible("shard", false)
			_set_visible("wallpatch", false)
		"oil_rain", "acid_rain":
			_set_visible("grainboat", false)
			_set_visible("syrup", true)
			_grow_from_corner("syrup")
			_set_visible("shard", false)
			_set_visible("wallpatch", false)
		"eternal_night":
			_set_visible("grainboat", false)
			_set_visible("syrup", false)
			_set_visible("wallpatch", false)
			_set_visible("shard", true)
			_sparkle("shard")
		"clear":
			_set_visible("grainboat", false)
			_set_visible("syrup", false)
			_set_visible("shard", false)
			_set_visible("wallpatch", true)
			_fade_in("wallpatch")
		_:
			for key in _nodes.keys():
				_set_visible(key, false)


func _set_visible(key: String, visible_now: bool) -> void:
	if not _nodes.has(key):
		return
	var node: TextureRect = _nodes[key]
	if _timers_has(key):
		_kill(key)
	if visible_now:
		node.visible = true
		var tw := create_tween()
		tw.tween_property(node, "modulate:a", 1.0, 0.5).from(0.0)
		_tweens[key] = tw
	elif node.visible:
		var tw := create_tween()
		tw.tween_property(node, "modulate:a", 0.0, 0.35)
		tw.tween_callback(func(): node.visible = false)
		_tweens[key] = tw


func _timers_has(key: String) -> bool:
	return _tweens.has(key) and _tweens[key] != null


func _kill(key: String) -> void:
	var tw: Tween = _tweens.get(key)
	if tw != null and tw.is_valid():
		tw.kill()
	_tweens.erase(key)


## 粮船：水平往返漂流
func _drift(key: String, distance: float, seconds: float) -> void:
	if not _nodes.has(key):
		return
	var node: TextureRect = _nodes[key]
	var base := node.position
	var tw := create_tween().set_loops()
	tw.tween_property(node, "position", base + Vector2(distance, 0), seconds)
	tw.tween_property(node, "position", base, seconds)
	_tweens[key] = tw


## 糖浆：从左下角 anchor 处 scale 0→1 长出来
func _grow_from_corner(key: String) -> void:
	if not _nodes.has(key):
		return
	var node: TextureRect = _nodes[key]
	node.pivot_offset = Vector2(0, node.size.y)
	node.scale = Vector2(0.2, 0.2)
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector2(1.0, 1.0), 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tweens[key] = tw


func _fade_in(key: String) -> void:
	if not _nodes.has(key):
		return
	var node: TextureRect = _nodes[key]
	node.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", 1.0, 1.0)
	_tweens[key] = tw


func _sparkle(key: String) -> void:
	if not _nodes.has(key):
		return
	var node: TextureRect = _nodes[key]
	var tw := create_tween().set_loops()
	tw.tween_property(node, "modulate:a", 0.45, 1.2).from(1.0)
	tw.tween_property(node, "modulate:a", 1.0, 1.2)
	_tweens[key] = tw
