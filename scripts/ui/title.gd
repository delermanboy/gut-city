extends Control
const ICON_DIR := "res://assets/art/ui/icons/"

## 标题界面：六块木牌菜单 + 图片字标。UI 层在 UiLayer(110)，不吃后处理色散。

@onready var status_label: Label = null   # 旧存档行已删，保留空引用避免旧调用炸（v4）

var _settings: Control
var _logo: Control
var _trial_btn: Button


func _ready() -> void:
	var boot_ms := Time.get_ticks_msec()
	GameState.load_settings()
	GameState.select_slot(_first_slot_with_save())
	_apply_doc_title()
	_build_menu_layout()
	_layer_above_post_process()
	_apply_calm_mood()
	_setup_scfa_particles()
	AudioManager.apply_volume()
	AudioManager.set_weather("calm")
	AudioManager.play_title_music()
	# 启动耗时埋点：标题首帧可见时才打（把导入/首帧字体重排算进去，不再受场景重复加载污染）
	if not GameState.startup_logged:
		GameState.report_startup_visible(Time.get_ticks_msec(), boot_ms)


## 标题四字 96 档（v2 §3）：字距 -2 收紧，四字一行不换行、不裁切；
## 96 档只给标题这一处，菜单主项 40 / 次项 26 / 再次 16（纵向）。
func _apply_doc_title() -> void:
	# 标题改用图片字标（封面自带），文字标题彻底停用：
	# 不再写 96 号 override（审计 ② 的 96 越档红随此收口），节点隐藏并留占位撑住版式。
	var label: Label = $Left/TitleLabel
	label.visible = false
	label.text = ""
	# 用占位块把副标题推离书法字标（字标压在上方留白区，副标题落在它下方单独一行）
	var left: VBoxContainer = $Left
	if left.get_node_or_null("TitleSpacer") == null:
		var spacer := Control.new()
		spacer.name = "TitleSpacer"
		spacer.custom_minimum_size = Vector2(0, 300)
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left.add_child(spacer)
		left.move_child(spacer, 0)
	# 副标题：16 号、字距 4、次要灰；脱离 VBox 绝对定位到字标下方单独一行（不再压墨迹）
	var subtitle: Label = left.get_node_or_null("SubtitleLabel")
	if subtitle != null:
		subtitle.add_theme_font_size_override("font_size", 16)
		subtitle.add_theme_color_override("font_color", Color("#8FA3B8"))
		var sub_font := FontVariation.new()
		sub_font.base_font = subtitle.get_theme_font("font")
		sub_font.spacing_glyph = 4
		subtitle.add_theme_font_override("font", sub_font)
		if subtitle.get_parent() == left:
			left.remove_child(subtitle)
			add_child(subtitle)
			subtitle.visible = false  # v3：除了字标与菜单不再加装饰文字
			subtitle.size = Vector2(700, 26)
	# 质感层：主视觉之上叠纸纹与暗角
	DocPaper.attach(self, false, true, false)
	# 独立字标：无标题底图 + 墨迹字标键控叠加（宽 560、锚点 80,120，可调）
	_build_logo_mark()


## 图缺失时才退回宋体 96 实时渲染（兜底，不是主路径）。
const USE_IMAGE_MARK := true
const IMAGE_MARK := "res://assets/branding/title_logo_clean_v1.png"
## 字标几何（1280×720 逻辑视口）：宽 400 → 高 225（贴图 1536×864）→ 落在 y 16..241；
## 菜单整列从「字标下沿 + 24」= 265 起排，六块牌合计 430 高 → 收在 695，底部留 25。
const LOGO_POS := Vector2(96, 16)
const LOGO_W := 400.0
const LOGO_GAP := 24.0


func _build_logo_mark() -> void:
	if USE_IMAGE_MARK and ResourceLoader.exists(IMAGE_MARK):
		_build_image_mark()
		return
	_build_serif_mark()


## 菜单起点：读字标真实 rect 算，不写死（字标换图/换宽时自动跟随，永不压字标）
func _menu_top() -> float:
	if _logo != null and is_instance_valid(_logo):
		return (_logo as Control).get_global_rect().end.y + LOGO_GAP
	return MENU_Y


func _build_image_mark() -> void:
	var logo := TextureRect.new()
	logo.name = "LogoMark"
	logo.texture = load(IMAGE_MARK)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.position = LOGO_POS
	var tex_size: Vector2 = (logo.texture as Texture2D).get_size()
	var aspect := 1.0 if tex_size.x <= 0.0 else tex_size.y / tex_size.x
	logo.size = Vector2(LOGO_W, LOGO_W * aspect)
	_logo = logo
	logo.stretch_mode = TextureRect.STRETCH_SCALE
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.material = _key_material()
	add_child(logo)   # 最后加 = 画在最上层，避免被封面/Vignette 盖掉
	var title_label: Label = $Left/TitleLabel
	title_label.visible = false


func _build_serif_mark() -> void:
	const SERIF := "res://assets/fonts/NotoSerifSC-Bold.otf"
	var logo := Label.new()
	logo.name = "LogoMark"
	logo.text = "菌邻城下"
	var face := FontVariation.new()
	face.base_font = load(SERIF) if ResourceLoader.exists(SERIF) else logo.get_theme_font("font")
	face.spacing_glyph = 6
	logo.add_theme_font_override("font", face)
	logo.add_theme_font_size_override("font_size", 96)
	logo.add_theme_color_override("font_color", Color("#F3E4C2"))
	logo.position = Vector2(88, 16)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)   # 最后一个加 = 画在最上层（封面/Vignette/Dim 之后），否则字标会被封面盖掉
	var title_label: Label = $Left/TitleLabel
	title_label.visible = false


func _key_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float a = smoothstep(0.12, 0.34, l);
	COLOR = vec4(c.rgb, a);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## 固定 360×64、间距 12、全部左对齐同一个 x；圆角 10 + 1px 描边；
## 四态：hover（描边青 + 亮 8% + 左 3px 青条）/ focus 选中（描边青绿 + 文字青绿）/
##       disabled（整体 45% + 文字 #46556A）/ pressed（下沉 1px + 底色暗 6%）。
## 每行左侧 24px 图标位（美术 24px 线性图标到位前用占位方块），右侧「▸」。

const MENU_X := 96.0
const MENU_Y := 265.0   # 兜底值：正常走 _menu_top()（字标下沿 + 24）
const MENU_W := 360.0
const MENU_TOTAL_H := 430.0   # 76+68+56+68+56+56 + 5×10
const MENU_H := 64.0
const MENU_GAP := 12
const MENU_ROW_GAP := 10        # v4 木牌错落行距
const MENU_W_PRIMARY := 340.0   # 主行动木牌宽
const MENU_H_PRIMARY := 76.0    # 主行动木牌高
const MENU_H_OTHER := 56.0      # 其余木牌高
const MENU_W_OTHER := 300.0     # 其余木牌宽
const MENU_INDENT := 16.0        # 其余项相对主行动右移
const MENU_ICON := 24.0
const MENU_PAD_L := 56.0
const C_MENU_BG := Color("#0B1220")
const C_MENU_BORDER := Color("#22304A")
const C_MENU_HOVER := Color("#4EC9E8")
const C_MENU_FOCUS := Color("#B8E62E")
const C_MENU_DISABLED := Color("#46556A")
const C_MENU_TEXT := Color("#ECEFF1")


## v4 菜单：木牌组件（美术侧维护，宿主只负责挂载 + 路由）
## 契约：signal selected(id) / set_enabled(id, on) / set_focus(id)；
## 六个 id 与旧 _add_menu_row 完全一致：start/continue/settings/trial/build/quit
const PLAQUES := "res://scenes/ui/MenuPlaques.tscn"
const MENU_SCENE := "res://ui/MenuButton.tscn"
## USE_PLAQUES_COMPONENT —— 谁/为什么/什么时候能切回：
##   谁：11-01 03:28 有人（非开发）把美术侧 MenuPlaques 组件接进 _build_menu_layout() 并在最前面 return 抢管菜单；
##   为什么停用：该组件是 5 行大字版（无图标 / 无 legend / 无 chevron / 体验退回单行），会把已定稿的 MenuV3 整条路径旁路掉，
const USE_PLAQUES_COMPONENT := false   # 定稿走 MenuV3（木牌贴图 + 图标 + legend + chevron）

var _menu_buttons: Dictionary = {}
var _plaques: Control


## 正式菜单：MenuPlaques（absolutely positioned，挂在场景根上，位置对齐 MENU_X/MENU_Y）。
## 注意：不能塞进 $Left（VBoxContainer 会覆盖子节点 position），否则木牌会全部叠到顶上。
func _add_menu_row(parent: VBoxContainer, id: String, title: String, sub: String,
		icon_path: String, handler: Callable, disabled: bool = false, caption: String = "", width: float = MENU_W_OTHER, indent: float = MENU_INDENT, height: float = MENU_H_OTHER) -> void:
	var packed := load(MENU_SCENE) as PackedScene
	if packed == null:
		return
	var wrap := MarginContainer.new()
	wrap.name = "Wrap_" + id
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_constant_override("margin_left", int(indent))
	wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(wrap)
	var btn := packed.instantiate()
	wrap.add_child(btn)
	btn.setup(id, title, sub, icon_path, caption)
	btn.apply_geometry(width, height)
	btn.disabled = disabled
	btn.pressed.connect(handler)
	if id == "start":
		btn.set_selected(true)
	_menu_buttons[id] = btn


## 正式菜单：MenuPlaques（美术侧组件，宿主只挂载 + 接路由）。
## 实测两条：① 必须挂在 $Left 里——直接 add_child 到场景根时整棵子树不渲染；
## ② 组件高 560，按字标下沿算出的可用高度缩放到刚好放下，别让「退出」被切在屏幕外。
func _build_menu_plaques() -> bool:
	var packed := load(PLAQUES) as PackedScene
	if packed == null:
		push_error("[标题] MenuPlaques 组件缺失：%s" % PLAQUES)
		return false
	var left: VBoxContainer = $Left
	left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# 组件原生 520×560，逻辑高 720：按 0.84 缩放后整列 470 高，贴底留 20px。
	# 位置固定由「底线对齐」算，不依赖字标实测（字标首次布局时序不稳）。
	const PLQ_SCALE := 1.0
	const VIEW_H := 720.0
	var top := 152.0   # 组件 560 高，152 + 560 = 712，六块全在屏内（底部留 8px）
	left.position = Vector2(MENU_X, top)
	for node_name in ["TitleSpacer", "TitleLabel", "SubtitleLabel", "Spacer", "MenuRow"]:
		var old := left.get_node_or_null(node_name)
		if old != null:
			(old as Control).visible = false
	_plaques = packed.instantiate()
	_plaques.name = "MenuPlaques"
	# 包一层普通 Control 再缩放：直接给组件设 scale 会被 VBoxContainer 的排布覆盖，
	# 套一层 holder 后缩放才稳定生效（实测）。
	var holder := Control.new()
	holder.name = "MenuHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = Vector2(520.0 * PLQ_SCALE, 560.0 * PLQ_SCALE)
	left.add_child(holder)
	holder.add_child(_plaques)
	_plaques.position = Vector2.ZERO
	_plaques.z_index = 10
	holder.scale = Vector2(PLQ_SCALE, PLQ_SCALE)
	_plaques.connect("selected", _on_plaque_selected)
	_plaques.call("set_enabled", "continue", GameState.has_save())
	_plaques.call("set_focus", "start")
	return true


func _on_plaque_selected(id: String) -> void:
	match id:
		"start":
			_on_new_pressed()
		"continue":
			_on_continue_pressed()
		"settings":
			_on_settings_pressed()
		"trial":
			_on_trial_pressed()
		"build":
			_on_colony_pressed()
		"quit":
			_on_quit_pressed()


## 「继续」的副标：存档槽位 + 时间（规格：只有这一行带副标）
func _continue_sub() -> String:
	if not GameState.has_save():
		return "暂无存档"
	return "槽%d · %s" % [GameState.current_slot, _slot_summary(GameState.current_slot)]


func _build_menu_layout() -> void:
	# 冲突记录（11-01 03:28 有人往本文件插了美术侧 MenuPlaques 分支并 return）：
	# 该组件是 5 行大字版（无图标 / 无 legend / 无 chevron），会把已定稿的 MenuV3 整条路径旁路掉。
	if USE_PLAQUES_COMPONENT and _build_menu_plaques():
		return   # 木牌组件接管菜单；下面的 MenuV3 一整套不再创建
	var left: VBoxContainer = $Left
	for node_name in ["TitleSpacer", "TitleLabel", "SubtitleLabel", "Spacer"]:
		var n := left.get_node_or_null(node_name)
		if n != null:
			(n as Control).visible = false
	left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left.position = Vector2(MENU_X, _menu_top())
	left.size = Vector2(MENU_W, MENU_TOTAL_H)
	left.add_theme_constant_override("separation", MENU_ROW_GAP)
	var menu := VBoxContainer.new()
	menu.name = "MenuV3"
	menu.add_theme_constant_override("separation", MENU_ROW_GAP)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(menu)
	_add_menu_row(menu, "start", "开始", "", ICON_DIR + "menu_start.png", _on_new_pressed, false, "NEW GAME", MENU_W_PRIMARY, 0.0, MENU_H_PRIMARY)
	_add_menu_row(menu, "continue", "继续", _continue_sub(), ICON_DIR + "menu_continue.png", _on_continue_pressed, false, "CONTINUE", MENU_W_OTHER, MENU_INDENT, 68.0)
	_add_menu_row(menu, "settings", "设置", "", ICON_DIR + "menu_settings.png", _on_settings_pressed, false, "SETTINGS", MENU_W_OTHER, MENU_INDENT, MENU_H_OTHER)
	_add_menu_row(menu, "trial", "体验", "3 分钟", ICON_DIR + "menu_trial.png", _on_trial_pressed, false, "DEMO", MENU_W_OTHER, MENU_INDENT, 68.0)
	_add_menu_row(menu, "build", "菌群构筑", "", ICON_DIR + "menu_build.png", _on_colony_pressed, false, "BUILD", MENU_W_OTHER, MENU_INDENT, MENU_H_OTHER)
	_add_menu_row(menu, "quit", "退出", "", ICON_DIR + "menu_quit.png", _on_quit_pressed, true, "QUIT", MENU_W_OTHER, MENU_INDENT, MENU_H_OTHER)

func _menu_style(delta: float, border: Color, left_bar: int = 0, sink: bool = false, dim: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var bg := C_MENU_BG
	bg.a = 0.72
	if delta > 0.0:
		bg = bg.lightened(delta)
	elif delta < 0.0:
		bg = bg.darkened(-delta)
	var border_color := border
	if dim:
		bg.a *= 0.45
		border_color.a *= 0.45
	sb.bg_color = bg
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(1)
	sb.border_color = border_color
	if left_bar > 0:
		sb.border_width_left = left_bar
		sb.border_color = C_MENU_HOVER
	sb.content_margin_left = MENU_PAD_L
	sb.content_margin_right = 40.0
	sb.content_margin_top = 1.0 if sink else 0.0
	sb.content_margin_bottom = 0.0 if sink else 1.0
	return sb



func _build_slot_row() -> void:
	pass   # 旧槽位行已删（存档信息只留在「继续」副标里）


func _on_slot_selected(slot: int) -> void:
	GameState.select_slot(slot)


func _refresh_slots() -> void:
	pass   # 旧槽位行已删（v4：存档信息只留在「继续」的副标里）


func _slot_summary(slot: int) -> String:
	if not GameState.has_save(slot):
		return ""
	var f := FileAccess.open(GameState.slot_path(slot), FileAccess.READ)
	if f == null:
		return "损坏"
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return "损坏"
	var saved_at := str((parsed as Dictionary).get("saved_at", ""))
	if saved_at.length() >= 16:
		return "%s-%s %s:%s" % [saved_at.substr(5, 2), saved_at.substr(8, 2), saved_at.substr(11, 2), saved_at.substr(14, 2)]
	return str((parsed as Dictionary).get("chapter_title", "存档"))


func _first_slot_with_save() -> int:
	for slot in [1, 2, 3]:
		if GameState.has_save(slot):
			return slot
	return 1


## SCFA 白点沿美术标好的暗通道流动（左下 → 右上）
func _setup_scfa_particles() -> void:
	var particles := ScfaParticles.new()
	particles.name = "ScfaParticles"
	add_child(particles)
	var dim := get_node_or_null("Dim")
	if dim != null:
		move_child(particles, dim.get_index() + 1)


## 标题页用稳态氛围：暗角 0.30、冷调 #1B2A4A
func _apply_calm_mood() -> void:
	var pp := get_node_or_null("/root/PostProcess")
	if pp != null and pp.has_method("set_mood"):
		pp.set_mood(0.30, Color("#1B2A4A"))


## 3 分钟体验入口：进体验模式（不覆盖正式存档）
func _on_colony_pressed() -> void:
	SceneRouter.goto_colony()


## 理由：试玩者是来摸玩法的，开场是给完整流程的仪式感；漏斗上沿多一秒就掉人。
## 对照：开始（新游戏）→ 该槽没看过则播 Opening；继续（读档）→ 永远不播。
func _on_trial_pressed() -> void:
	if GameState.start_trial():
		SceneRouter.goto_story()


func _on_new_pressed() -> void:
	GameState.select_slot(GameState.current_slot)
	GameState.start_new_run()
	# 开场动画放在第一章开始之前：该槽没看过就播，播完直接进 Story（继续读档不播）
	if not GameState.opening_seen_slot():
		GameState.mark_opening_seen()
		GameState.opening_target = "story"
		SceneRouter.goto_opening()
		return
	SceneRouter.goto_story()


func _on_continue_pressed() -> void:
	if GameState.load_game():
		SceneRouter.goto_story()
	else:
		push_warning("TITLE load_game failed: 存档损坏，无法继续")


func _on_settings_pressed() -> void:
	if _settings == null:
		_settings = load("res://scenes/Settings.tscn").instantiate()
		add_child(_settings)
		var ui_layer := get_node_or_null("UiLayer")
		if ui_layer != null:
			_settings.reparent(ui_layer)
	_settings.open()


func _on_quit_pressed() -> void:
	# 不许直接退：先播完鸣谢（游戏内版 24.000s），播完由 QuitGate 调 quit。
	# 窗口关闭请求走同一个入口（NOTIFICATION_WM_CLOSE_REQUEST）。
	QuitGate.request_quit()


func _save_summary() -> String:
	var f := FileAccess.open(GameState.save_path, FileAccess.READ)
	if f == null:
		return "存在存档"
	var txt := f.get_as_text()
	f.close()
	var d: Variant = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		return "存档损坏"
	var saved_at := str(d.get("saved_at", ""))
	# "2026-10-30T21:24:58" → "10-30 21:24"
	var nice := saved_at
	if saved_at.length() >= 16:
		nice = "%s-%s %s:%s" % [saved_at.substr(5, 2), saved_at.substr(8, 2), saved_at.substr(11, 2), saved_at.substr(14, 2)]
	return "存档：%s · %s" % [str(d.get("chapter_title", "未命名章节")), nice]

## UI 提到后处理之上（后处理 CanvasLayer 固定 layer=100）：
## 背景/主视觉进 BgLayer(90) 继续吃暗角/颗粒/色散，界面进 UiLayer(110) 保持锐利，
func _layer_above_post_process() -> void:
	if get_node_or_null("UiLayer") != null:
		return
	var bg_layer := CanvasLayer.new()
	bg_layer.name = "BgLayer"
	bg_layer.layer = 90
	add_child(bg_layer)
	# Control 一旦 reparent 进 CanvasLayer，锚点会按新父级重算 → rect 变 (0,0,0,0)，
	# 字标整块看不见（RobustE2E 三档分辨率都读到 0,0,0,0 就是这个）。所以先存 rect，reparent 后钉回去。
	# 只钉「固定位置」的节点（LogoMark）；Bg/KeyArt/Vignette/Dim 是全屏拉伸节点，锚点自己会重新铺满，
	# 对它们写 size 会被引擎警告 "non-equal opposite anchors will have their size overridden"。
	var logo_rect := Rect2()
	var had_logo := false
	for n in ["Bg", "KeyArt", "Vignette", "Dim", "LogoMark", "ScfaParticles"]:
		var c := get_node_or_null(n)
		if c != null:
			if n == "LogoMark" and c is Control:
				logo_rect = Rect2((c as Control).position, (c as Control).size)
				had_logo = true
			c.reparent(bg_layer)
	var ui := CanvasLayer.new()
	ui.name = "UiLayer"
	ui.layer = 110
	add_child(ui)
	for n in ["Left", "BottomInfo", "Footer", "QuitBtn", "ChoiceScrim"]:
		var c2 := get_node_or_null(n)
		if c2 != null:
			c2.reparent(ui)
	if had_logo:
		var lg := bg_layer.get_node_or_null("LogoMark") as Control
		if lg != null:
			lg.position = logo_rect.position
			lg.size = logo_rect.size
	# reparent 之后重钉几何（CanvasLayer 不是 Control，锚点/尺寸会被重置）
	var box := get_node_or_null("UiLayer/Left") as VBoxContainer
	if box != null:
		box.set_anchors_preset(Control.PRESET_TOP_LEFT)
		box.position = Vector2(MENU_X, _menu_top())
		box.size = Vector2(MENU_W, MENU_TOTAL_H)
	var bottom2 := get_node_or_null("UiLayer/BottomInfo") as VBoxContainer
	if bottom2 != null:
		bottom2.position = Vector2(MENU_X, _menu_top() + MENU_TOTAL_H + 24.0)


## 残留清理：旧路径的槽位行/存档行/右上退出按钮一律不画（v4 只留六块木牌 + 版本号）
func _clean_legacy_nodes() -> void:
	for n in ["Left/SlotRow", "Left/StatusLabel", "QuitBtn", "BottomInfo"]:
		var c := get_node_or_null(n)
		if c != null:
			(c as Control).visible = false