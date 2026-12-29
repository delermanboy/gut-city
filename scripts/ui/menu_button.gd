extends Button
class_name TitleMenuButton
## 标题菜单按钮（视觉规格 v4 木牌）·分层结构，不用一个 StyleBoxFlat 糊完。
## 分层（从下往上）：外投影 Panel → 木牌贴图 Base（tag_normal/tag_primary @2x）→ 刻痕光条 Bar → 图标 → 主标/副标 → legend → chevron。
## 五态由 AnimationPlayer 驱动（idle/hover/selected/pressed/disabled，90–140ms ease-out，不缩放不弹跳）。
## 用法：MenuButton.new() 或场景实例化后调用 setup(id, 主标, 副标, 图标路径, legend)；信号 pressed 照常。

const ROW_SIZE := Vector2(360, 64)
const ICON_SIZE := 24.0
const ICON_LEFT := 24.0
const TEXT_LEFT := 52.0
const CHEVRON_PAD_R := 20.0          # chevron 固定右内边距 20
const CHEVRON_W := 24.0
const LEGEND_GAP_CHEVRON := 40.0    # legend 右端与 chevron 左界的最小空档（Chief 定：40，永不相交）
const LEGEND_GAP_TITLE := 32.0      # legend 与主标的最小空档（Chief 定：32）
const LEGEND_GAP_FALLBACK := [28.0, 24.0]   # 300 宽牌挤不下时逐级让步，仍不许叠字
const C_BAR_IDLE := Color("#5FE3C0")
const C_BAR_HOVER := Color("#7BF0D0")
const C_MENU_FOCUS := Color("#B8E62E")
const TAG_NORMAL := "res://assets/art/ui/tag_normal@2x.png"
const TAG_PRIMARY := "res://assets/art/ui/tag_primary@2x.png"
const C_BAR_SELECTED := Color("#C8E86A")

var row_id := ""
var _state := "idle"
var _selected := false
var _content_base: Dictionary = {}
var row_width := 360.0

## 注意：grain 层已撤（换木牌贴图后贴图自带材质），代码里不要再引用 $Grain，
## 否则每条菜单一行 "Node not found: Grain" ERROR（测试员 SM-03 报的 6 条）。
@onready var base: TextureRect = $Base
@onready var bar: ColorRect = $Bar
@onready var icon_rect: TextureRect = $Icon
var placeholder: ColorRect = null   # 占位块已从场景移除（图标到货）
@onready var title_label: Label = $Title
@onready var sub_label: Label = $Sub
@onready var chevron: Label = $Chevron
@onready var en_label: Label = $En
@onready var shadow: Panel = $Shadow
@onready var anim: AnimationPlayer = $Anim


func _ready() -> void:
	custom_minimum_size = ROW_SIZE
	size_flags_horizontal = Control.SIZE_FILL
	# 主标字距 +2（Label 原生没有字距，用 FontVariation）
	var face := FontVariation.new()
	face.base_font = title_label.get_theme_font("font")
	face.spacing_glyph = 2
	title_label.add_theme_font_override("font", face)
	# 阳刻受光：字浅色，下缘一道深色投影（不加描边、不叠副本）
	title_label.add_theme_color_override("font_color", Color("#E4F3EC"))
	title_label.add_theme_color_override("font_shadow_color", Color(0.024, 0.078, 0.086, 0.55))
	title_label.add_theme_constant_override("shadow_offset_x", 0)
	title_label.add_theme_constant_override("shadow_offset_y", 1)
	_build_animations()
	mouse_entered.connect(func() -> void:
		if not disabled:
			_apply("hover"))
	mouse_exited.connect(func() -> void:
		if not disabled:
			_apply("selected" if _selected else "idle"))
	button_down.connect(func() -> void:
		if not disabled:
			_apply("pressed"))
	button_up.connect(func() -> void:
		if not disabled:
			_apply("selected" if _selected else "hover"))
	focus_entered.connect(func() -> void: _apply("selected"))
	focus_exited.connect(func() -> void: _apply("idle"))
	_apply("disabled" if disabled else ("selected" if _selected else "idle"))


## 一次性装好一行：id / 主标 / 副标 / 图标路径（空 = 占位色块）/ 右侧 legend
func setup(new_id: String, title_text: String, sub_text: String = "", icon_path: String = "", caption: String = "") -> void:
	row_id = new_id
	name = "Menu_" + new_id
	if is_node_ready():
		_fill(title_text, sub_text, icon_path, caption)
	else:
		ready.connect(func() -> void: _fill(title_text, sub_text, icon_path, caption), CONNECT_ONE_SHOT)


func _fill(title_text: String, sub_text: String, icon_path: String, caption: String = "") -> void:
	# 字号全屏统一：主标 20 / 副标 12（「开始」不特殊）
	title_label.add_theme_font_size_override("font_size", 20)
	sub_label.add_theme_font_size_override("font_size", 12)
	title_label.text = title_text
	sub_label.text = sub_text
	sub_label.visible = sub_text != ""
	# 右侧英文小字：12 号、字距 +2。原来是白色 18% 不透明（实测 1.6:1，等于看不见），
	# 现改成同主标色系的浅刻字 + 下缘 1px 深影（与 Title 同一套阳刻受光语言），裸字对比 ≥2.5:1。
	en_label.text = caption
	en_label.visible = caption != ""
	var en_face := FontVariation.new()
	en_face.base_font = en_label.get_theme_font("font")
	en_face.spacing_glyph = 2
	en_label.add_theme_font_override("font", en_face)
	# 图标优先用 @2x（48px）贴图显示到 24 逻辑像素：1.5 倍拉伸后等于 48→36，是「缩下来」不是「拉上去」
	var hi_path := icon_path.replace(".png", "@2x.png")
	if icon_path != "" and ResourceLoader.exists(hi_path):
		icon_rect.texture = load(hi_path)
	elif icon_path != "" and ResourceLoader.exists(icon_path):
		icon_rect.texture = load(icon_path)
		icon_rect.modulate = Color.WHITE
		if placeholder != null and placeholder.get_parent() != null:
			placeholder.get_parent().remove_child(placeholder)
	else:
		icon_rect.texture = null   # 图标未到：保留占位色块（IconPlaceholder）
	# 光学居中到中文主标第一行（两行结构对齐整块中心会偏低）
	icon_rect.position = Vector2(ICON_LEFT, title_label.position.y + (30.0 - ICON_SIZE) * 0.5)
	_capture_base()


func set_selected(on: bool) -> void:
	_selected = on
	_apply("selected" if on and not disabled else "idle")


func set_row_disabled(on: bool) -> void:
	disabled = on
	_apply("disabled" if on else ("selected" if _selected else "idle"))


func set_state(next: String) -> void:
	_apply(next)


## v4 木牌：宽高都可配（主行动 340×76 / 其余 300×56，两行牌 68），子节点按新高度重新居中
func apply_geometry(w: float, h: float) -> void:
	row_width = w
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	custom_minimum_size = Vector2(w, h)
	if base != null:
		var tex_path := TAG_PRIMARY if w >= 320.0 else TAG_NORMAL
		if ResourceLoader.exists(tex_path):
			base.texture = load(tex_path)
		# Base 用固定尺寸子节点（锚点全 0）：牌面严格等于按钮 rect，
		# 五态的位移 tween 也不会改动它的高度（锚点拉满时 tween position 会顺带改 size，
		# 之前正是这条把牌面画成 320×88 并打出 6 条 non-equal-opposite-anchors 警告）。
		base.size = Vector2(w, h)
		base.position = Vector2.ZERO
	if bar != null:
		bar.position = Vector2(8.0, 10.0)   # 刻痕光条嵌在牌内：让开凿边的毛边，上下各内缩 10
		bar.size = Vector2(3.0, maxf(8.0, h - 20.0))
	var two_line := sub_label != null and sub_label.visible
	if two_line:
		title_label.position = Vector2(TEXT_LEFT, h * 0.5 - 24.0)
		sub_label.position = Vector2(TEXT_LEFT, h * 0.5 + 6.0)
	else:
		title_label.position = Vector2(TEXT_LEFT, (h - 24.0) * 0.5)
	icon_rect.position = Vector2(ICON_LEFT, (h - ICON_SIZE) * 0.5 if not two_line else title_label.position.y + (30.0 - ICON_SIZE) * 0.5)
	_layout_legend(w, h)
	_capture_base()


## legend（右侧英文小字）几何夹取：右端给 chevron 留 40px 空档、左端与主标留 32px 空档。
## 任何一行都不允许 legend 压到主标或 chevron；实在放不下宁可不画（不叠字）。
func _layout_legend(w: float, h: float) -> void:
	if chevron != null:
		chevron.position = Vector2(w - CHEVRON_PAD_R - CHEVRON_W, (h - 28.0) * 0.5)
	if en_label == null:
		return
	var chevron_left := w - CHEVRON_PAD_R - CHEVRON_W
	var legend_right := chevron_left - LEGEND_GAP_CHEVRON
	var ink := 0.0
	if en_label.text != "":
		var f := en_label.get_theme_font("font")
		if f != null:
			ink = f.get_string_size(en_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var title_ink := 0.0
	if title_label != null and title_label.text != "":
		var tf := title_label.get_theme_font("font")
		if tf != null:
			title_ink = tf.get_string_size(title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	if ink <= 0.0:
		en_label.visible = false
		en_label.size = Vector2(0, 0)
		return
	var legend_left_min := TEXT_LEFT + title_ink + LEGEND_GAP_TITLE
	var box_w := legend_right - legend_left_min
	for gap in LEGEND_GAP_FALLBACK:
		if box_w >= ink:
			break
		legend_left_min = TEXT_LEFT + title_ink + float(gap)
		box_w = legend_right - legend_left_min
	if box_w < ink:
		en_label.visible = false       # 放不下就不画，绝不允许压字
		en_label.size = Vector2(0, 0)
		return
	en_label.visible = true
	en_label.position = Vector2(legend_left_min, (h - 18.0) * 0.5)
	en_label.size = Vector2(box_w, 18)
	en_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func apply_width(w: float) -> void:
	apply_geometry(w, ROW_SIZE.y)


func current_state() -> String:
	return _state


func _capture_base() -> void:
	_content_base.clear()
	for n in [icon_rect, title_label, sub_label, en_label, chevron]:
		if n != null:
			_content_base[n] = n.position


## 内容整体下沉（pressed 2px，90–140ms ease-out）
func _sink(amount: float) -> void:
	for n in _content_base.keys():
		var b: Vector2 = _content_base[n]
		var tw := create_tween()
		tw.tween_property(n, "position", b + Vector2(0.0, amount), 0.12) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _apply(next: String) -> void:
	_state = next
	_sink(2.0 if next == "pressed" else 0.0)
	if anim != null and anim.has_animation(next):
		anim.play(next)
	chevron.visible = _selected
	bar.visible = _selected
	title_label.modulate.a = 1.0 if _selected else 0.88
	icon_rect.self_modulate = C_MENU_FOCUS if _selected else Color.WHITE
	# 五态：idle 贴图原亮度；hover 上浮 2px + 亮 8%；selected +4%；pressed 下沉 2px + 暗 10%；disabled 去饱和 45%
	var lift := 0.0
	var tint := Color(1, 1, 1, 1)
	match next:
		"hover":
			lift = -2.0
			tint = Color(1.08, 1.08, 1.08, 1.0)
		"pressed":
			lift = 2.0
			tint = Color(0.90, 0.90, 0.90, 1.0)
		"disabled":
			tint = Color(0.55, 0.55, 0.55, 0.55)
	if next == "selected":
		tint = Color(1.04, 1.04, 1.04, 1.0)
	if base != null:
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(base, "position:y", lift, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(base, "self_modulate", tint, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ---------- 五态动画（AnimationPlayer，统一 90–140ms ease-out，无缩放无弹跳） ----------

func _build_animations() -> void:
	if anim.has_animation("idle"):
		return
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _anim_state(0.0, 0.0, 0.0, 0.0, 0.12, 18.0, 0.0))
	lib.add_animation("hover", _anim_state(1.0, 0.0, 0.0, 0.0, 1.0, 26.0, 2.0))
	lib.add_animation("selected", _anim_state(0.35, 1.0, 0.0, 0.0, 1.0, 20.0, 0.0))
	lib.add_animation("pressed", _anim_state(0.5, 0.0, 1.0, 0.0, 1.0, 10.0, 0.0))
	lib.add_animation("disabled", _anim_state(0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0))
	anim.add_animation_library("", lib)


## 生成一段状态动画：着色器四个混合量 + 阴影模糊 + 内容下移
func _anim_state(hover: float, selected: float, pressing: float, dis: float,
		bar: float, blur: float, icon_shift: float) -> Animation:
	var a := Animation.new()
	a.length = 0.12
	var tracks := {
		"Base:material:shader_parameter/hover": hover,
		"Base:material:shader_parameter/selected": selected,
		"Base:material:shader_parameter/pressing": pressing,
		"Base:material:shader_parameter/disabled": dis,
		"Base:material:shader_parameter/bar_alpha": bar,
		"Base:material:shader_parameter/icon_shift": icon_shift * 0.01,
	}
	for path in tracks.keys():
		var t := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(t, path)
		a.track_insert_key(t, 0.0, tracks[path])
		a.value_track_set_update_mode(t, Animation.UPDATE_CONTINUOUS)
	# 外投影：浮起时加深（0.85 → 1.0）
	var sh := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(sh, "Shadow:modulate:a")
	a.track_insert_key(sh, 0.0, 0.85 + hover * 0.15)
	# 统一 ease-out
	for i in a.get_track_count():
		a.track_set_interpolation_type(i, Animation.INTERPOLATION_CUBIC)
		a.track_set_interpolation_loop_wrap(i, false)
	return a
