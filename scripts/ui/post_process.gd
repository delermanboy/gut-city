extends Node
## 后处理自安装器：作为 Autoload 加载后，自动在全屏最上层挂一个后处理层。
## 场景里无需任何改动。

const SHADER_PATH := "res://assets/shaders/post_process.gdshader"

var _layer: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial


func _ready() -> void:
	_install()
	get_tree().root.size_changed.connect(_resize)


func _install() -> void:
	var shader: Shader = load(SHADER_PATH)
	if shader == null:
		push_warning("PostProcess: shader not found")
		return
	_mat = ShaderMaterial.new()
	_mat.shader = shader

	_layer = CanvasLayer.new()
	_layer.layer = 100
	_layer.name = "PostProcessLayer"
	add_child(_layer)

	_rect = ColorRect.new()
	_rect.name = "PostProcessRect"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.material = _mat
	_layer.add_child(_rect)
	_resize()


func _resize() -> void:
	# 全屏靠锚点撑满（CanvasLayer 子控件的锚点相对视口），不要手动设 size，
	# 否则 Godot 会报 “non-equal opposite anchors” 警告并把 size 覆盖回去。
	if _rect == null or not is_inside_tree():
		return
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 剧情可以用它做氛围：冷暖、暗角强度
func set_mood(strength: float, tint: Color) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("vignette_strength", clampf(strength, 0.0, 1.2))
	_mat.set_shader_parameter("tint_shadow", Vector3(tint.r, tint.g, tint.b))


func set_amount(value: float) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("tint_amount", clampf(value, 0.0, 0.6))
