extends Control
## 设置页：文本速度 / 主音量 / 全屏。设置存 user://settings.json，跨启动保留。

signal closed

## 制作名录覆盖层（懒建；关掉时只隐藏，不重建）
var _credits: Control

@onready var speed_slider: HSlider = $Panel/VBox/SpeedRow/SpeedSlider
@onready var speed_value: Label = $Panel/VBox/SpeedRow/SpeedValue
@onready var volume_slider: HSlider = $Panel/VBox/VolumeRow/VolumeSlider
@onready var volume_value: Label = $Panel/VBox/VolumeRow/VolumeValue
@onready var fullscreen_toggle: CheckButton = $Panel/VBox/FullRow/FullToggle
@onready var close_btn: Button = $Panel/VBox/CloseBtn


func _ready() -> void:
	visible = false
	z_index = 12
	close_btn.pressed.connect(close)
	BtnSkin.apply(close_btn, "secondary")
	speed_slider.value_changed.connect(_on_speed_changed)
	volume_slider.value_changed.connect(_on_volume_changed)
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	_build_extra_toggles()


## 无障碍/动效两个开关（UI 设计系统 §5）：控件在代码里加，避免场景文件反复冲突
func _build_extra_toggles() -> void:
	var vbox: VBoxContainer = $Panel/VBox
	var motion_toggle := CheckButton.new()
	motion_toggle.name = "ReduceMotionToggle"
	motion_toggle.text = "减少动效"
	motion_toggle.add_theme_font_size_override("font_size", 18)
	motion_toggle.button_pressed = GameState.is_reduce_motion()
	motion_toggle.toggled.connect(func(on: bool):
		GameState.set_setting("reduce_motion", on)
		GameState.save_settings())
	vbox.add_child(motion_toggle)
	vbox.move_child(motion_toggle, close_btn.get_index())
	_build_slot_row()
	_build_replay_button()
	_build_credits_button()


## 三个槽各一枚文字按钮，名字 Slot1Btn/Slot2Btn/Slot3Btn——测试按名字找，不再靠路径猜。
## 形态沿用 v3：0 圆角、无卡片、无发光；当前槽用 ▸ + 亮色，不画选中框。
func _build_slot_row() -> void:
	var vbox: VBoxContainer = $Panel/VBox
	var row := HBoxContainer.new()
	row.name = "SlotRow"
	row.add_theme_constant_override("separation", 18)
	var cap := Label.new()
	cap.name = "SlotCaption"
	cap.text = "存档槽"
	cap.add_theme_font_size_override("font_size", 18)
	cap.add_theme_color_override("font_color", Color(0.84, 0.86, 0.82, 0.9))
	row.add_child(cap)
	for i in [1, 2, 3]:
		var btn := Button.new()
		btn.name = "Slot%dBtn" % i
		btn.text = "槽 %d" % i
		btn.flat = true
		btn.focus_mode = Control.FOCUS_ALL
		btn.custom_minimum_size = Vector2(96, 40)
		btn.add_theme_font_size_override("font_size", 18)
		btn.add_theme_color_override("font_color", Color(0.78, 0.82, 0.84, 0.92))
		btn.add_theme_color_override("font_hover_color", Color("#EFE6D2"))
		btn.add_theme_color_override("font_pressed_color", Color("#8FA82A"))
		btn.add_theme_color_override("font_focus_color", Color("#EFE6D2"))
		var base := StyleBoxFlat.new()
		base.bg_color = Color(0, 0, 0, 0)
		base.set_corner_radius_all(0)
		base.border_width_bottom = 1
		base.border_color = Color(0.55, 0.57, 0.55, 0.35)
		btn.add_theme_stylebox_override("normal", base)
		var hov := base.duplicate() as StyleBoxFlat
		hov.border_color = Color(0.95, 0.72, 0.30, 0.75)
		btn.add_theme_stylebox_override("hover", hov)
		var down := base.duplicate() as StyleBoxFlat
		down.border_color = Color(0.55, 0.60, 0.20, 0.9)
		btn.add_theme_stylebox_override("pressed", down)
		var foc := base.duplicate() as StyleBoxFlat
		foc.border_width_bottom = 2
		foc.border_color = Color(0.95, 0.72, 0.30, 0.95)
		btn.add_theme_stylebox_override("focus", foc)
		var off := base.duplicate() as StyleBoxFlat
		off.border_color = Color(0.45, 0.46, 0.45, 0.18)
		btn.add_theme_stylebox_override("disabled", off)
		btn.add_theme_color_override("font_disabled_color", Color(0.6, 0.62, 0.6, 0.35))
		# `for i in [1,2,3]` 的 i 是 Variant，必须显式 int 才能被闭包安全捕获
		var slot_index: int = int(i)
		btn.pressed.connect(func() -> void:
			GameState.select_slot(slot_index)
			_refresh_slot_marks()
			AudioManager.play_sfx("click"))
		row.add_child(btn)
		BtnSkin.apply(btn, "slim")
	vbox.add_child(row)
	vbox.move_child(row, close_btn.get_index())
	_refresh_slot_marks()


func _refresh_slot_marks() -> void:
	var row := $Panel/VBox.get_node_or_null("SlotRow")
	if row == null:
		return
	for i in [1, 2, 3]:
		var btn := row.get_node_or_null("Slot%dBtn" % i) as Button
		if btn == null:
			continue
		var here: bool = int(GameState.current_slot) == int(i)
		# 不用「▸」标当前槽：三款字体都没有 U+25B8（队规 11-01：箭头/勾叉/项目符号一律出图，
		# 不进文案）。当前槽靠两件事就够读——文案带「当前」+ 荧光绿字色。
		btn.text = ("槽 %d · 当前" % i) if here else ("槽 %d" % i)
		btn.add_theme_color_override("font_color",
			Color("#B8E62E") if here else Color(0.78, 0.82, 0.84, 0.92))


## 「重看开场」：显式重播入口（不看 opening_shown 旗标；标题页之外的唯一入口）
func _build_replay_button() -> void:
	var vbox: VBoxContainer = $Panel/VBox
	var replay := Button.new()
	replay.name = "ReplayOpeningBtn"
	replay.text = "重看开场"
	replay.custom_minimum_size = Vector2(200, 52)
	replay.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	replay.pressed.connect(_on_replay_opening)
	BtnSkin.apply(replay, "secondary")
	vbox.add_child(replay)
	vbox.move_child(replay, close_btn.get_index())


## 屏是覆盖层，不是新场景：Esc 回退直接回到设置页，存档/音量这些状态不用重建。
func _build_credits_button() -> void:
	var vbox: VBoxContainer = $Panel/VBox
	var btn := Button.new()
	btn.name = "CreditsBtn"
	btn.text = "制作名录"
	btn.custom_minimum_size = Vector2(200, 46)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn.pressed.connect(_on_credits_pressed)
	vbox.add_child(btn)
	vbox.move_child(btn, close_btn.get_index())
	BtnSkin.apply(btn, "slim")


func _on_credits_pressed() -> void:
	if _credits == null:
		_credits = load("res://scenes/Credits.tscn").instantiate()
		_credits.closed.connect(func() -> void: visible = true)
		var host := get_parent()
		if host == null:
			host = self
		host.add_child(_credits)
	else:
		_credits.visible = true
	visible = false


func _on_replay_opening() -> void:
	visible = false
	SceneRouter.goto_opening()


func open() -> void:
	visible = true
	_refresh()


func close() -> void:
	visible = false
	closed.emit()


func _refresh() -> void:
	var speed := GameState.text_speed_multiplier()
	speed_slider.value = speed
	speed_value.text = "%.1f×" % speed
	var volume := float(GameState.ui_settings.get("master_volume", 0.8))
	volume_slider.value = volume * 100.0
	volume_value.text = "%d%%" % roundi(volume * 100.0)
	fullscreen_toggle.set_pressed_no_signal(bool(GameState.ui_settings.get("fullscreen", false)))
	_refresh_slot_marks()


func _on_speed_changed(value: float) -> void:
	GameState.set_setting("text_speed", value)
	speed_value.text = "%.1f×" % value


func _on_volume_changed(value: float) -> void:
	GameState.set_setting("master_volume", value / 100.0)
	volume_value.text = "%d%%" % roundi(value)
	# 拖动时实时生效（Master 总线就是设置页这条）
	AudioManager.apply_volume()


func _on_fullscreen_toggled(pressed: bool) -> void:
	GameState.set_setting("fullscreen", pressed)
