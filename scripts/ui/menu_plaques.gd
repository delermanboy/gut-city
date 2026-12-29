extends Control
## 城门木牌菜单组件（美术线交付；接线归工程师，勿动 Title.tscn / ui/MenuButton.tscn）
##   signal selected(id: String)
##   func set_enabled(id: String, on: bool)
## 附加：func set_focus(id: String)  # 键盘/手柄导航用
## id: start / continue / settings / trial / build / quit
## 自包含：贴图 assets/art/ui/wip_plank_menu_v6.png（v5 压暗20% 降饱和15% 顶缘青高光减半）；根节点 520×560 逻辑空间；
## 槽位信息由宿主场景放组件外；六块牌 = 三段木纹 region × 水平镜像，不重样。

signal selected(id: String)

const PLANK_TEX := "res://assets/art/ui/wip_plank_menu_v6.png"
const IDS := ["start", "continue", "settings", "trial", "build", "quit"]
const LABELS := ["开 始", "继 续", "设 置", "体验 · 3 分钟", "菌群构筑", "退 出"]
const WIDTHS := [500.0, 490.0, 480.0, 470.0, 460.0, 450.0]
const MAIN_H := 104.0
const ITEM_H := 76.0
const GAP := 10.0
const MAIN_IDX := 0
const MOTIF_DIR := "res://assets/art/ui/icons/"
## 焦点箭头：出图（队规 11-01，箭头不进文案）。产品路径一律 ResourceLoader。
const ARROW_TEX: Texture2D = preload("res://assets/art/ui/motif_continue.png")

const TEAL := Color("#B8E62E")
const AMBER := Color("#C9862E")
const PAPER := Color("#E8E4D8")

## 实测过的问题：hover 只有亮度 +8.2%、行剖面峰位不动；按下直接发信号、点了零反馈。
## 位移作用在**整行容器**上（木头/字/图标/箭头一起动），只动木头的话字和图标留在原地，看着像 bug。
const HOVER_RISE := -2.0     # hover 抬起（设计空间 px，负 = 上）
const HOVER_IN := 0.09       # 进入用时
const HOVER_GAIN := 1.08     # 亮度倍数
const PRESS_DROP := 2.0      # 按下下沉
const PRESS_IN := 0.06       # 按下用时
const PRESS_GAIN := 0.92     # 按下亮度倍数
const ROW_RETURN := 0.14     # 松手回位用时

var _enabled := {}
var _hover := ""
var _focus := "start"
var _f_bold: SystemFont
var _parts := {}
var _row: Control = null          # 正在构建的那一行的容器（_build_plank 期间有效）
var _row_tw := {}                 # 牌 id -> 正在跑的位移 tween（同一行只留一条）
var _icon_fallback := {}  # 牌 id -> 兜底原因（空 = 两态齐全），供 QA 回查兜底分支


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_f_bold = SystemFont.new()
	_f_bold.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC"])
	_f_bold.font_weight = 700
	var y := 0.0
	for i in IDS.size():
		var id: String = IDS[i]
		_enabled[id] = id != "quit"
		_build_plank(i, y)
		y += (MAIN_H if i == MAIN_IDX else ITEM_H) + GAP
	_refresh_all()


func set_enabled(id: String, on: bool) -> void:
	if not _enabled.has(id):
		return
	_enabled[id] = on
	if not on and _hover == id:
		_hover = ""
	_refresh(id)


func set_focus(id: String) -> void:
	if not _enabled.has(id) or not _enabled[id]:
		return
	if _focus == id:
		return
	var old := _focus
	_focus = id
	_refresh(old)
	_refresh(id)


func _row_y(i: int) -> float:
	var y := 0.0
	for j in i:
		y += (MAIN_H if j == MAIN_IDX else ITEM_H) + GAP
	return y


func _build_plank(i: int, y: float) -> void:
	var id: String = IDS[i]
	var is_main := i == MAIN_IDX
	var pw: float = WIDTHS[i]
	var ph := MAIN_H if is_main else ITEM_H

	# 整行容器：行内元素全按设计空间绝对坐标摆放（y 里已经含了行偏移），容器固定在 (0,0)、
	# 位移只改容器的 position，子节点不动 → 木头/字/图标/箭头**一起**抬起或下沉。
	var row := Control.new()
	row.name = "Row_" + id
	row.position = Vector2.ZERO
	row.size = Vector2(1000, 1000)   # 只是容器，不裁剪；子节点用绝对坐标，尺寸不影响布局
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_row = row

	# 淡投影
	_grad_rect(Vector2(10, y + ph - 3), Vector2(pw - 34, 18),
		Vector2(0.5, 0.0), Vector2(0.5, 1.0), [Color(0, 0, 0, 0.30), Color(0, 0, 0, 0)])

	# 木牌：v5 贴图（左上一枚章 + 顶光已烘焙），region 略收边防 alpha 溢出
	var tr := TextureRect.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = _load_tex(PLANK_TEX)
	atlas.region = Rect2(0, 6, 680, 140)
	tr.texture = atlas
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.flip_h = (i % 2 == 1)
	tr.position = Vector2(0, y)
	tr.size = Vector2(pw, ph)
	tr.pivot_offset = Vector2(pw * 0.5, ph * 0.5)
	tr.rotation_degrees = 0.8 if (i % 2 == 0) else -0.8
	tr.mouse_filter = Control.MOUSE_FILTER_STOP
	tr.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	page_add(tr)
	tr.mouse_entered.connect(_on_hover.bind(id))
	tr.mouse_exited.connect(_on_unhover.bind(id))
	tr.gui_input.connect(_on_plank_input.bind(id))

	# 挂的痕迹：顶边中央小钉孔 + 孔下两道细绳磨痕
	var cx := pw * 0.5
	_dot(Vector2(cx, y + 7), 4.5, Color(0, 0, 0, 0.60))
	_line(Vector2(cx - 5, y + 13), 2, 12, Color(0, 0, 0, 0.30))
	_line(Vector2(cx + 3, y + 13), 2, 12, Color(0, 0, 0, 0.30))

	# 焦点暖光（默认隐藏，focus 态显示）
	var wash := _grad_rect(Vector2(40, y + 5), Vector2(pw - 46, ph - 10),
		Vector2(1.0, 0.5), Vector2(0.0, 0.5),
		[Color(1.0, 0.82, 0.45, 0.22), Color(1.0, 0.82, 0.45, 0.0)])
	wash.visible = false

	# 文字（漆在牌面，带 1px 压暗阴影）
	var lab := Label.new()
	lab.text = LABELS[i]
	lab.position = Vector2(64 if is_main else 56, y + (32 if is_main else 24))
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lab.add_theme_font_override("font", _f_bold)
	lab.add_theme_font_size_override("font_size", 36 if is_main else 24)
	lab.add_theme_color_override("font_color", PAPER)
	lab.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	lab.add_theme_constant_override("shadow_offset_x", 1)
	lab.add_theme_constant_override("shadow_offset_y", 2)
	page_add(lab)

	# 刻痕图标（阴刻 + 激活态两枚）。两态到齐就走两态；缺哪一态单独走兜底分支，并在 _icon_fallback 里立案
	var pair := _resolve_motif(id)
	var mo_n: ImageTexture = pair["n"]
	var mo_a: ImageTexture = pair["a"]
	var mo_fb: String = pair["fb"]
	var mo := TextureRect.new()
	mo.texture = mo_n
	mo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mo.size = Vector2(56, 56)
	mo.position = Vector2(pw - 92, y + (ph - 56) * 0.5)
	mo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_add(mo)

	# ── 兜底分支（单独标记，可回查）──
	# 美术没给 active 贴图时，用「刻痕光条 + 图标提亮」顶替 active 态，保证 hover/focus 仍有 ≤200ms 可见反馈。
	# 该分支持续打印 [ICON_FALLBACK]，并可从 icon_fallback_report() 读到是哪一块牌、缺哪一态。
	var mo_bar: ColorRect = null
	if mo_fb != "":
		mo_bar = ColorRect.new()
		mo_bar.name = "MotifCarveBar_" + id
		mo_bar.color = AMBER
		mo_bar.position = Vector2(pw - 92, y + (ph - 56) * 0.5 + 57)
		mo_bar.size = Vector2(56, 2)
		mo_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mo_bar.visible = false
		page_add(mo_bar)

	# 焦点语言：图标 + 琥珀短底线（仅主牌用）。
	# 图标出图不进文案（队规 11-01）：三款字体都没有 U+25B8「▸」，写进字里就是豆腐块。
	# 这条路径目前是休眠的（title.gd USE_PLAQUES_COMPONENT = false），但门禁会扫到字符串，
	# 而且哪天打开就是现成的豆腐块——所以按最终形态写成 TextureRect，不留符号。
	var arrow: TextureRect = null
	var under: ColorRect = null
	if is_main:
		arrow = TextureRect.new()
		arrow.texture = ARROW_TEX
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		arrow.position = Vector2(22, y + 40)
		arrow.size = Vector2(24, 24)
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.modulate = AMBER
		arrow.visible = false
		page_add(arrow)
		under = ColorRect.new()
		under.color = AMBER
		under.position = Vector2(64, y + 82)
		under.size = Vector2(88, 2)
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		under.visible = false
		page_add(under)

	_parts[id] = {"tr": tr, "lab": lab, "wash": wash, "arrow": arrow, "under": under,
		"mo": mo, "mo_n": mo_n, "mo_a": mo_a, "mo_fb": mo_fb, "mo_bar": mo_bar, "row": row}
	_row = null


## 图标两态解析：优先真两态，缺态返回空并落到兜底分支。
## 返回 {n: ImageTexture, a: ImageTexture, fb: String, key: String}
## fb 取值：""（两态齐全）/ "no_active"（缺激活态）/ "no_normal"（缺阴刻本体）/ "no_trial"（体验牌专用图标未到，临时借图鉴图标）
func _resolve_motif(id: String) -> Dictionary:
	var key := id
	if id == "trial" and not _tex_ready("menu_trial@2x.png") and not _tex_ready("menu_trial.png"):
		# 体验牌专用图标未到货：临时借图鉴图标。此分支单独立案，图标一到位自动改走两态，不用再改代码。
		_mark_icon_fallback(id, "no_trial")
		key = "gallery"
	var n := _load_tex(MOTIF_DIR + "menu_" + key + "@2x.png")
	if n == null:
		n = _load_tex(MOTIF_DIR + "menu_" + key + ".png")
	var a := _load_tex(MOTIF_DIR + "menu_" + key + "_active@2x.png")
	if a == null:
		a = _load_tex(MOTIF_DIR + "menu_" + key + "_active.png")
	var fb := ""
	if n == null:
		fb = "no_normal"
	elif a == null:
		fb = "no_active"
	if fb == "no_active" or fb == "no_normal":
		_mark_icon_fallback(id, fb)
	return {"n": n, "a": a, "fb": fb, "key": key}


func _tex_ready(fname: String) -> bool:
	# 同上：导出包里裸 png 不在磁盘上，只有 .ctex，必须问 ResourceLoader
	return ResourceLoader.exists(MOTIF_DIR + fname)


func _mark_icon_fallback(id: String, reason: String) -> void:
	_icon_fallback[id] = reason
	push_warning("[ICON_FALLBACK] %s: %s — 走刻痕光条 + 提亮兜底" % [id, reason])


## 供 QA / 自检读取：{牌 id: 原因}，空字典表示六块牌两态齐全
func icon_fallback_report() -> Dictionary:
	return _icon_fallback.duplicate()


func _on_hover(id: String) -> void:
	if not _enabled[id]:
		return
	_hover = id
	_refresh(id)
	_set_row_state(id, "hover")


func _on_unhover(id: String) -> void:
	if _hover == id:
		_hover = ""
	_refresh(id)
	_set_row_state(id, "idle")


func _on_plank_input(event: InputEvent, id: String) -> void:
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		# 松手回到当前 hover 位（指针可能已经移开）
		_set_row_state(id, "hover" if _hover == id else "idle")
		return
	if not _enabled[id]:
		return
	_set_row_state(id, "press")
	selected.emit(id)
	# 手指/鼠标可能立刻移开：0.18s 后按当前状态复位，别卡在按压位
	await get_tree().create_timer(0.18).timeout
	if _parts.has(id):
		_set_row_state(id, "hover" if _hover == id else "idle")


## 整行位移 + 亮度。三种状态：idle / hover / press（减少动效时位移照做但时长归零——
## 位移是**状态指示**不是装饰，砍掉玩家就分不清自己点到哪一块）
func _set_row_state(id: String, state: String) -> void:
	var p: Dictionary = _parts.get(id, {})
	var row: Control = p.get("row")
	if row == null:
		return
	var dy := 0.0
	var gain := 1.0
	var dur := ROW_RETURN
	match state:
		"hover":
			dy = HOVER_RISE
			gain = HOVER_GAIN
			dur = HOVER_IN
		"press":
			dy = PRESS_DROP
			gain = PRESS_GAIN
			dur = PRESS_IN
	if GameState.is_reduce_motion():
		dur = 0.0
	if _row_tw.has(id):
		var old: Tween = _row_tw[id]
		if old != null and old.is_valid():
			old.kill()
	var tw := create_tween()
	tw.bind_node(row)
	tw.set_parallel(true)
	tw.tween_property(row, "position:y", dy, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(row, "modulate", Color(gain, gain, gain), dur).set_trans(Tween.TRANS_SINE)
	_row_tw[id] = tw


func _refresh_all() -> void:
	for id in IDS:
		_refresh(id)


func _refresh(id: String) -> void:
	var p: Dictionary = _parts[id]
	var is_main: bool = IDS.find(id) == MAIN_IDX
	var tr: TextureRect = p["tr"]
	var lab: Label = p["lab"]
	var wash: TextureRect = p["wash"]
	var arrow: TextureRect = p["arrow"]
	var under: ColorRect = p["under"]
	var mo: TextureRect = p["mo"]
	var mo_bar: ColorRect = p["mo_bar"]
	if not _enabled[id]:
		tr.modulate = Color(0.40, 0.42, 0.50)
		lab.add_theme_color_override("font_color", Color(0.50, 0.52, 0.58))
		mo.texture = p["mo_n"]
		mo.modulate = Color(0.45, 0.48, 0.55, 0.55)
		wash.visible = false
		if mo_bar: mo_bar.visible = false
		if arrow: arrow.visible = false
		if under: under.visible = false
		return
	if id == _focus:
		tr.modulate = Color(1.06, 1.05, 1.0)
		lab.add_theme_color_override("font_color", TEAL if is_main else PAPER)
		_apply_motif_active(mo, mo_bar, p, 1.0)
		wash.modulate = Color(1, 1, 1, 1.0)
		wash.visible = true
		if arrow: arrow.visible = true
		if under: under.visible = true
	elif id == _hover:
		tr.modulate = Color(1.0, 1.0, 1.0)
		lab.add_theme_color_override("font_color", PAPER)
		_apply_motif_active(mo, mo_bar, p, 0.95)
		wash.modulate = Color(1, 1, 1, 0.45)
		wash.visible = true
		if arrow: arrow.visible = false
		if under: under.visible = false
	else:
		tr.modulate = Color(0.80, 0.84, 0.94)
		lab.add_theme_color_override("font_color", PAPER)
		mo.texture = p["mo_n"]
		mo.modulate = Color(1, 1, 1, 0.88)
		if mo_bar: mo_bar.visible = false
		wash.visible = false
		if arrow: arrow.visible = false
		if under: under.visible = false


## 激活态：有 active 贴图就切贴图；没有就走兜底分支（刻痕光条 + 图标提亮），
## 兜底分支由 _icon_fallback 单独记录，回查用 icon_fallback_report()。
func _apply_motif_active(mo: TextureRect, mo_bar: ColorRect, p: Dictionary, alpha: float) -> void:
	var act: ImageTexture = p["mo_a"]
	if act != null:
		mo.texture = act
		mo.modulate = Color(1, 1, 1, alpha)
		if mo_bar: mo_bar.visible = false
		return
	mo.texture = p["mo_n"]
	mo.modulate = Color(1.22, 1.16, 1.06, alpha)   # 提亮一档：无贴图也能看出状态变了
	if mo_bar:
		mo_bar.visible = true
		mo_bar.modulate.a = 1.0 if alpha >= 0.99 else 0.62


func page_add(n: Node) -> void:
	# _build_plank 期间挂到该行的容器里（整行位移用），其余情况照旧挂在 page 上
	if _row != null:
		_row.add_child(n)
		return
	add_child(n)


func _dot(center: Vector2, radius: float, color: Color) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([color, Color(color.r, color.g, color.b, color.a * 0.6), Color(color.r, color.g, color.b, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 32
	gt.height = 32
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.position = center - Vector2(radius, radius)
	tr.size = Vector2(radius * 2, radius * 2)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_add(tr)


func _line(pos: Vector2, w: float, h: float, color: Color) -> void:
	_grad_rect(pos, Vector2(w, h), Vector2(0.5, 0.0), Vector2(0.5, 1.0),
		[color, Color(color.r, color.g, color.b, 0)])


func _grad_rect(pos: Vector2, ssize: Vector2, from: Vector2, to: Vector2, colors: Array) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var pc := PackedColorArray()
	for c in colors:
		pc.append(c)
	g.colors = pc
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = from
	gt.fill_to = to
	gt.width = 64
	gt.height = 64
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.position = pos
	tr.size = ssize
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_add(tr)
	return tr


## 贴图一律走 ResourceLoader（原因见 mealplan_view.gd 同名函数）：
## globalize_path + Image.load_from_file 在编辑器里成立、在导出包里静默变 null，
## 木牌菜单会变成「看得见字、点得着、但没有牌」的鬼界面。
func _load_tex(res_path: String) -> Texture2D:
	if not ResourceLoader.exists(res_path):
		push_warning("MenuPlaques missing texture: " + res_path)
		return null
	var tex := ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		push_warning("MenuPlaques load failed: " + res_path)
	return tex

