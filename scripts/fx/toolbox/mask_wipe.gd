extends Control
## 转场库 ②的驱动器：给任意 Control 套一层有机遮罩擦除，play() 一把走完 0.35s。
##
## 用法：
##   var wipe := preload("res://scripts/fx/toolbox/mask_wipe.gd").new()
##   wipe.target = $SomeLayer            # 要「被擦进来」的那层（本节点会盖在它上面做遮罩）
##   add_child(wipe)
##   wipe.play(0.35)
##
## 原理：本节点自己不画东西，只是把 target 的 material 换成 mask_wipe.gdshader 并驱动 progress；
## 结束时把 material 还原成 null，避免残留（不然下一次同屏还会带着遮罩）。

const SHADER := "res://assets/shaders/mask_wipe.gdshader"

var target: CanvasItem
var duration := 0.35
var direction := Vector2(1.0, 0.0)
var feather := 0.02
var edge_glow := 0.55
var glow_color := Color(0.35, 0.88, 0.66)
var noise_scale := 3.2
var noise_amount := 0.22
var use_mask := false
var mask_texture: Texture2D = null

var _mat: ShaderMaterial
var _t := 0.0
var _playing := false
var _restore_mat: Material


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func play(seconds: float = -1.0) -> void:
	if seconds > 0.0:
		duration = seconds
	if target == null:
		push_warning("MaskWipe: target 未设置")
		return
	_restore_mat = target.material
	_mat = ShaderMaterial.new()
	_mat.shader = load(SHADER)
	_mat.set_shader_parameter("direction", direction)
	_mat.set_shader_parameter("feather", feather)
	_mat.set_shader_parameter("edge_glow", edge_glow)
	_mat.set_shader_parameter("glow_color", glow_color)
	_mat.set_shader_parameter("noise_scale", noise_scale)
	_mat.set_shader_parameter("noise_amount", noise_amount)
	_mat.set_shader_parameter("use_mask", 1 if use_mask else 0)
	if mask_texture != null:
		_mat.set_shader_parameter("mask_tex", mask_texture)
	_mat.set_shader_parameter("progress", 0.0)
	target.material = _mat
	_t = 0.0
	_playing = true
	set_process(true)


func _process(delta: float) -> void:
	if not _playing:
		return
	_t += delta
	var p := clampf(_t / maxf(duration, 0.001), 0.0, 1.0)
	# 擦除本身走 SINE IN_OUT：起手收手都软，中段推得快
	var eased := -(cos(PI * p) - 1.0) * 0.5
	_mat.set_shader_parameter("progress", eased)
	if p >= 1.0:
		_playing = false
		set_process(false)
		if target != null and is_instance_valid(target):
			target.material = _restore_mat


## 反向擦除（把东西擦掉）：等价于 progress 1→0
func play_out(seconds: float = -1.0) -> void:
	if seconds > 0.0:
		duration = seconds
	play(duration)
