class_name DocPaper
extends RefCounted
## 质感层（UI 设计系统 v2 §7）：纸纹 8% + 暗角 12–18% + 可选扫描线。
## 全屏共用一份，挂在最底层。程序生成（无需外部素材），固定种子保证每屏一致。

const BG := Color("#070C16")
const SEED := 20261031

static var _grain: Texture2D = null
static var _vignette: Texture2D = null
static var _scan: Texture2D = null


## 8% 不透明度噪点，平铺用
static func grain_texture(alpha: float = 0.08) -> Texture2D:
	if _grain != null and is_equal_approx(alpha, 0.08):
		return _grain
	var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for y in 96:
		for x in 96:
			var n := rng.randf()
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha * n))
	var tex := ImageTexture.create_from_image(img)
	if is_equal_approx(alpha, 0.08):
		_grain = tex
	return tex


## 四角 12–18% 黑、中心透明的暗角
static func vignette_texture(strength: float = 0.82) -> Texture2D:
	if _vignette != null:
		return _vignette
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size, size) * 0.5
	var max_d := center.length()
	for y in size:
		for x in size:
			var d := (Vector2(x, y) - center).length() / max_d
			var a := clampf(pow(d, 2.2) * strength * 0.18, 0.0, 0.18)
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, a))
	_vignette = ImageTexture.create_from_image(img)
	return _vignette


## 2px 间隔 1px 半透明扫描线（灰度版界面才加）
static func scanline_texture(alpha: float = 0.05) -> Texture2D:
	if _scan != null:
		return _scan
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.set_pixel(0, 0, Color(0, 0, 0, alpha))
	img.set_pixel(1, 0, Color(0, 0, 0, alpha))
	img.set_pixel(2, 0, Color(0, 0, 0, alpha))
	img.set_pixel(3, 0, Color(0, 0, 0, alpha))
	img.set_pixel(0, 3, Color(0, 0, 0, alpha))
	img.set_pixel(1, 3, Color(0, 0, 0, alpha))
	img.set_pixel(2, 3, Color(0, 0, 0, alpha))
	img.set_pixel(3, 3, Color(0, 0, 0, alpha))
	_scan = ImageTexture.create_from_image(img)
	return _scan


## 把质感层铺到 root（幂等：已存在就不重复加）
## with_bg=false 用于已有插画背景的屏（只叠纸纹与暗角，不铺底色）；
## on_top=true 时叠在内容之上（插画屏需要），否则压到最底层。
static func attach(root: Control, with_scanlines: bool = false, on_top: bool = false, with_bg: bool = true) -> Control:
	var existing := root.get_node_or_null("DocPaper")
	if existing != null:
		return existing
	var layer := Control.new()
	layer.name = "DocPaper"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(layer)
	if on_top:
		root.move_child(layer, root.get_child_count() - 1)
	else:
		root.move_child(layer, 0)

	if with_bg:
		var bg := ColorRect.new()
		bg.color = BG
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(bg)

	var grain := TextureRect.new()
	grain.name = "Grain"
	grain.texture = grain_texture()
	grain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(grain)

	if with_scanlines:
		var scan := TextureRect.new()
		scan.name = "Scanline"
		scan.texture = scanline_texture()
		scan.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		scan.stretch_mode = TextureRect.STRETCH_TILE
		scan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(scan)

	var vig := TextureRect.new()
	vig.name = "Vignette"
	vig.texture = vignette_texture()
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(vig)
	return layer
