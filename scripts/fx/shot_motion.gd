extends Control
class_name ShotMotion
## 宣传片 · 镜头运动包（可复用、可 seek）
## 用法（视频师）：
##   var m := ShotMotion.new()
##   add_child(m)
##   m.bind_layers([远, 中, 近])        # 或 m.bind_single(tex_rect) 走单层推拉
##   m.preset = ShotMotion.Preset.PUSH_IN
##   m.apply(t)                          # 任意时刻求值；配合逐帧出图/录屏
## 四个预设都是「位移/缩放/柔焦」三个自由度，不依赖具体图片，任何静帧直接套。
## 纪律：不改变构图重心，不做出入画面之外的运动；推拉幅度默认 ≤6%。

enum Preset { PUSH_IN, PULL_OUT, PAN_PARALLAX, FOCUS_BREATH }

const PARALLAX_RATIO: Array[float] = [1.6, 1.28, 1.0]
const PAN_MIN_SCALE := 1.16

@export var preset: Preset = Preset.PUSH_IN
@export var duration: float = 2.5
@export var push_from: float = 1.00
@export var push_to: float = 1.06
@export var pan_px: float = 40.0          # 中景总位移（px，1280 设计空间）
@export var blur_from: float = 0.0
@export var blur_to: float = 18.0
@export var overscan: float = 1.12        # 视差层预留放大，避免露边

var _layers: Array[TextureRect] = []
var _blur_mats: Array[ShaderMaterial] = []


func bind_layers(layers: Array[TextureRect]) -> void:
	_layers = layers
	_blur_mats.clear()
	for tr in _layers:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/focus_blur.gdshader")
		mat.set_shader_parameter("tex_size", Vector2(1280, 720))
		mat.set_shader_parameter("radius_px", 0.0)
		tr.material = mat
		_blur_mats.append(mat)
		tr.pivot_offset = Vector2(640, 360)
	for i in _layers.size():
		_layers[i].scale = Vector2(overscan, overscan)


func bind_single(tr: TextureRect) -> void:
	bind_layers([tr])


## 求值：t 为秒（0..duration 之外会被钳住）
## 定位统一由 pivot_offset=(640,360) 负责缩放中心 → position 恒为 (dx, 0)。
## 旧版写 position = 640 − 640×scale，与 pivot 重复补偿，画面整体偏 77px（1080p 116px）。
func apply(t: float) -> void:
	var x := clampf(t / maxf(duration, 0.001), 0.0, 1.0)
	var eo := sin(x * PI * 0.5)                     # ease-out
	var ei := 1.0 - cos(x * PI * 0.5)               # ease-in
	var eio := -(cos(PI * x) - 1.0) * 0.5           # ease-in-out

	match preset:
		Preset.PUSH_IN:
			var s: float = lerpf(push_from, push_to, eo)
			for tr in _layers:
				tr.scale = Vector2(s, s) * overscan
				tr.position = Vector2.ZERO
		Preset.PULL_OUT:
			var s2: float = lerpf(push_to, push_from, eo)
			for tr in _layers:
				tr.scale = Vector2(s2, s2) * overscan
				tr.position = Vector2.ZERO
		Preset.PAN_PARALLAX:
			var k := eio
			for i in _layers.size():
				var ratio: float = PARALLAX_RATIO[mini(i, PARALLAX_RATIO.size() - 1)]
				var dx: float = (k - 0.5) * pan_px * ratio
				# 缩放 ≥1.16 且足够盖住本层最大位移；位移再钳进留白，双保险不露边
				var need: float = 1.0 + (absf(pan_px * ratio * 0.5) + 2.0) / 640.0
				var s3: float = maxf(maxf(overscan, PAN_MIN_SCALE), need)
				_layers[i].scale = Vector2(s3, s3)
				var margin: float = (s3 - 1.0) * 640.0 - 1.0
				dx = clampf(dx, -margin, margin)
				_layers[i].position = Vector2(dx, 0)
		Preset.FOCUS_BREATH:
			var b: float = lerpf(blur_from, blur_to, ei)
			for m in _blur_mats:
				m.set_shader_parameter("radius_px", b)

	# 其余预设：position 归零即居中（缩放中心由 pivot_offset 负责）
	if preset != Preset.PAN_PARALLAX:
		for i in _layers.size():
			_layers[i].position = Vector2.ZERO

# ─────────────────────────────────────────────────────────────────────────────
# 1) CanvasItem 只能挂一个 material。bind_layers() 会把 focus_blur 设到图层上，
#    外部先挂的材质（如宣传片 promo_grade 调色 shader）会被静默覆盖——
#    表现为「参数怎么改画面都不变」。要叠加，必须先 bind 再挂自己的材质，或合成同一个 shader。
# 2) 已修（动效师 11-01）：PAN_PARALLAX 每帧把缩放抬到 max(overscan, 1.16, 位移所需)，
#    位移再钳进 (scale−1)×640 的留白内；剪辑台那层钳位可以拆掉。
# ─────────────────────────────────────────────────────────────────────────────
