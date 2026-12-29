extends Control
class_name MealPlanView
## 设计基准 docs/art/mealplan_mock_v14.png。谁都不许另写一份坐标——两处坐标一漂移，
## 「用 mock 重出一张、与 v14 逐像素一致」这条判据就再也过不了。
## 规矩：凹槽三段 18/56/16（余 10 为间距）｜凹槽占牌宽 78%｜小字只留三处｜名字不许压图

const W := 1920
const H := 1080
const BG := "res://assets/art/bg/wip_mealplan_bench_v1.png"
const BEAM := "res://assets/art/ui/mat_beam.png"
const LAMP := "res://assets/art/ui/mat_lamp.png"
const CARD := "res://assets/art/ui/mat_card.png"
const CARD2 := "res://assets/art/ui/wip_card_plaque_v2.png"
const BEAM2 := "res://assets/art/ui/wip_beam_plank_v2.png"
const LAMP2 := "res://assets/art/ui/wip_lamp_brass_v2.png"
const TAG_PRIMARY := "res://assets/art/ui/tag_primary.png"
const TAG_NORMAL := "res://assets/art/ui/tag_normal.png"
const FOOD_DIR := "res://assets/art/ui/food/"

# ── 刻字参数（mock 与实机共用这一组数）：阴刻＝上缘阴影 + 下缘受光 ──
const INK := Color("#EBD8B4")
const INK_DIM := Color("#C9B48E")
const OUTLINE := Color(0.09, 0.05, 0.02, 0.62)      # 只留 1px 分离描边，不做厚包边
const OUTLINE_W := 1
const SHADOW := Color(0, 0, 0, 0.62)                # 上缘阴影（落点 −2y，光从左上来）
const SHADOW_OFF := Vector2(0, -2)
const LIP := Color(1.0, 0.894, 0.706, 0.34)         # 下缘受光亮边（+2y）
const LIP_OFF := 2.0

# ── 凹槽分段（占凹槽高）──────────────────────────────────────
const BAND_NAME := 0.18
const BAND_GAP := 0.05
const BAND_IMG := 0.56
const BAND_STAT := 0.16
const INSET_X := 0.11      # 左右各 11% → 凹槽宽 = 牌宽 78%
const INSET_Y := 0.105

const BEAM_Y := 890.0
const BEAM_H := 190.0
const SLOT_AO := 3.0        # 槽口外沿的近黑 AO 宽度（给「凿」一点厚度）

const CARDS := [
	{"name": "糖浆", "stat": "纤 0 · 油 0 · 糖 4", "food": "food_syrup.png",
		"pos": Vector2(975, 452), "size": Vector2(290, 390), "rot": -6.0,
		"name_px": 30, "tint": Color(1.0, 0.94, 0.86)},
	{"name": "油滴", "stat": "纤 0 · 油 4 · 糖 0", "food": "food_oil_drop.png",
		"pos": Vector2(1290, 410), "size": Vector2(315, 430), "rot": 4.5,
		"name_px": 35, "tint": Color(0.94, 0.97, 1.0)},
	{"name": "粗纤维", "stat": "纤 2 · 油 0 · 糖 0", "food": "food_cellulose.png",
		"pos": Vector2(1600, 470), "size": Vector2(285, 375), "rot": -3.5,
		"name_px": 32, "tint": Color(1.06, 1.02, 0.96)},
]

const LAMPS := [
	{"x": 200.0, "y": 296.0, "h": 212.0, "on": true},
	{"x": 340.0, "y": 320.0, "h": 190.0, "on": true},
	{"x": 522.0, "y": 288.0, "h": 226.0, "on": true},
	{"x": 724.0, "y": 328.0, "h": 184.0, "on": false},
]

## 实机页面里由 MealPlan 控制；dev 截图入口自己关掉，避免重建两遍
var auto_build := true
## 数据入口：实机页面把实时状态喂进来；默认值 = mock v14 的演示值，
## 所以 dev 截图的像素与 v14 逐字节一致，改数据不改版式。
var state := {
	"round": 2,
	"rounds_total": 3,
	"diversity": 3,
	"scfa": 12,
	"scfa_goal": 20,
	"lamp_on": -1,      # <0 = 用 LAMPS 常量里的演示灯位；实机传实际在岗数
	"cards": [],        # 空 = 用 CARDS 里的演示三张（其余字段按位置从 CARDS 继承）
	"primary_text": "落料 · 结算本回合",
	"secondary_text": "继续剧情 →",
	"secondary_visible": true,   # false = 次槽整条不出现（结算中）
}


## 手牌：实机把三张牌的名字/属性/食材图喂进来，版式位置仍按 CARDS 的第 i 套继承，
## 这样「数据变了、版式不变」。空数组 = 用演示三张。
func _cards_effective() -> Array:
	var custom: Array = state.get("cards", [])
	if custom.is_empty():
		return CARDS
	var out: Array = []
	for i in custom.size():
		var one: Dictionary = (CARDS[i % CARDS.size()] as Dictionary).duplicate()
		one.merge(custom[i], true)
		out.append(one)
	return out
var f_reg: SystemFont
var f_bold: SystemFont


func _ready() -> void:
	_init_fonts()
	if auto_build:
		rebuild()


## 字体只建一次（两个入口共用，避免各建一套导致字重不一致）
func _init_fonts() -> void:
	if f_reg != null:
		return
	f_reg = SystemFont.new()
	f_reg.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC"])
	f_bold = SystemFont.new()
	f_bold.font_names = f_reg.font_names
	f_bold.font_weight = 700


## 清空后整屏重建：状态变一次就 rebuild 一次，画面永远等于状态，不留手工补丁
func rebuild() -> void:
	_init_fonts()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	size = Vector2(W, H)
	_build(self)


func _shot(path: String) -> void:
	var sc := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--meal-scale="):
			sc = float(a.trim_prefix("--meal-scale="))
	var vp := SubViewport.new()
	vp.size = Vector2i(int(W * sc), int(H * sc))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var page := Control.new()
	page.size = Vector2(W, H)
	page.scale = Vector2(sc, sc)
	vp.add_child(page)
	_build(page)
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	print("MEAL_SHOT err=", img.save_png(ProjectSettings.globalize_path(path)), " size=", img.get_width(), "x", img.get_height())
	get_tree().quit()


func _build(page: Control) -> void:
	var bg := TextureRect.new()
	bg.texture = _load_tex(BG)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.size = Vector2(W, H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(bg)
	_radial(page, Vector2(420, 300), 700.0, Color(0, 0, 0, 0.40))
	# ① 挂墙木牌：屏名 + 回合刻痕（字一律有载体，不裸浮）
	_build_header(page)
	# 背景吊灯保持可见，四盏 = 菌群点名册（在岗就亮、断代就灭）
	var lamp_on := int(state.get("lamp_on", -1))
	for li in LAMPS.size():
		var lp: Dictionary = LAMPS[li]
		var lx: float = lp["x"]
		var ly: float = lp["y"]
		var lh: float = lp["h"]
		var lw: float = lh * 0.667
		var is_on: bool = bool(lp["on"]) if lamp_on < 0 else li < lamp_on
		if is_on:
			_radial(page, Vector2(lx + lw * 0.5, ly + lh * 0.55), lh * 0.62, Color(1.0, 0.84, 0.52, 0.18))
		else:
			# 灭灯：**底图 wip_mealplan_bench_v1.png 的四个灯位本来就画着亮铜灯**，
			# 实测（docs/tech/_check/lamp-probe.log）：把四盏 sprite 藏掉，灯位反而更亮
			# （bg_only mean 0.218 / 灭灯 0.152 / 全亮 0.263）——也就是说光调 sprite 的 modulate
			# 永远压不住底图那盏灯。所以先在灯位盖一片冷暗影把底图的铜光压下去，再叠暗铜剪影。
			_radial(page, Vector2(lx + lw * 0.5, ly + lh * 0.52), lh * 0.74, Color(0.03, 0.045, 0.07, 0.80))
		var lamp := _tex(page, LAMP2, Vector2(lx, ly), Vector2(lw, lh))
		lamp.modulate = Color(1, 1, 1) if is_on else Color(0.34, 0.38, 0.46)

	# ② 吊灯下：菌群多样性的点名册牌
	_build_roster(page)

	# ③ 灶台上：短链脂肪酸的木牌
	_build_scfa(page)
	_build_legend(page)

	# ⑤ 手牌：散落（角差 −6°/+4.5°/−3.5°，底边错开），凹槽内三段互不重叠
	for c in _cards_effective():
		_build_card(page, c)

	# ⑥ 梁：木梁横铺 → 两枚木牌按钮
	_tex(page, BEAM2, Vector2(0, 800), Vector2(W, 400))
	_build_round_on_beam(page)
	_build_buttons(page)


## 挂墙木牌：屏名（本屏唯一最大字号）+ 回合 + 三道刻痕，全部凿在这块牌上
func _build_header(page: Control) -> void:
	var board := Rect2(128, 110, 430, 92)
	var h := _plate(page, board, 0.0)
	_text_center(h, "配餐 · 粮食站", Rect2(30, 22, board.size.x - 60, 48), 30, INK, true)


## 回合：不并进账牌，单独刻在梁上作计牌区，三道刻痕逐回合点亮
func _build_round_on_beam(page: Control) -> void:
	var rnd := int(state.get("round", 2))
	_carved(page, "第 %d 回合" % rnd, Vector2(1600, 958), 20, INK, true)
	# 三道石面凹槽 = 还剩几回合：当前道填琥珀，未亮的槽**也要看得见**（下唇受光），
	# 否则 1× 下只剩一根孤零零的黄条，玩家数不出 1/3。
	for i in 3:
		var r := Rect2(1596.0 + float(i) * 52.0, 988.0, 26.0, 46.0)
		_slot(page, r, 3)
		if i < rnd:
			_panel(page, Rect2(r.position.x + 2, r.position.y + 3, r.size.x - 4, r.size.y - 6),
				Color(0.96, 0.74, 0.34, 0.90), 2)
			_rect(page, Rect2(r.position.x + 2, r.position.y + 3, r.size.x - 4, 1.0), Color(0.35, 0.22, 0.08, 0.55))
		else:
			_panel(page, Rect2(r.position.x + 2, r.position.y + 3, r.size.x - 4, r.size.y - 6),
				Color(0.16, 0.11, 0.07, 0.66), 2)
			_rect(page, Rect2(r.position.x + 3, r.end.y - 4, r.size.x - 6, 2.0), Color(1.0, 0.86, 0.62, 0.34))


## 菌群多样性：四盏吊灯就是点名册，牌上只读「几种在岗」；灭的那盏一眼可数
func _build_roster(page: Control) -> void:
	# 落到墙面上、与吊灯错开（吊灯占到 y≈512）：和短链脂肪酸牌同一条竖列（x=124 / 宽 340），
	# 转角归零、按墙面木牌处理——原来 150 起、转 −0.6° 是「浮着的一块板」。
	var board := Rect2(124, 552, 340, 84)
	var h := _plate(page, board, 0.0, true, 0.76, 0.55)
	_text_center(h, "菌群多样性 · %d 种" % int(state.get("diversity", 3)), Rect2(20, 0, board.size.x - 40, board.size.y), 23, INK, true)


## 短链脂肪酸：一块立在灶台上的木牌，只刻一行读数——刻度已删（数值已把信息说完，刻度=分区进度条）
func _build_scfa(page: Control) -> void:
	# 去饱和压了 16%（sat 0.76），实机再压一次就是叠加两次、牌子会灰得像坏掉。
	# 所以这里只按 sat=0.76 实现一次，牌面亮度回到 0.55（= 美术定的 0.10–0.12 那一档）。
	# 两块牌都接同一个 sat，才不会一块灰木一块鲜橙。
	var board := Rect2(124, 692, 340, 96)
	var h := _plate(page, board, 0.8, false, 0.76, 0.55)
	_text_center(h, "短链脂肪酸 %d / %d" % [int(state.get("scfa", 12)), int(state.get("scfa_goal", 20))], Rect2(20, 0, board.size.x - 40, board.size.y), 23, INK, true)


## 纤 / 油 / 糖 图例：三个跟卡面同源的实物小样 + 刻字，挂在账牌下方
func _build_legend(page: Control) -> void:
	var board := Rect2(124, 818, 340, 62)
	var h := _plate(page, board, 0.9)
	var items := [["food_cellulose.png", "纤", 40.0], ["food_oil_drop.png", "油", 36.0], ["food_syrup.png", "糖", 38.0]]
	var x := 26.0
	for it in items:
		var tex: String = FOOD_DIR + str(it[0])
		var s: float = it[2]
		var t := _tex(h, tex, Vector2(x, (board.size.y - s) * 0.5 + 2), Vector2(s, s))
		t.modulate = Color(1, 1, 1, 0.96)
		_carved(h, str(it[1]), Vector2(x + s + 6, (board.size.y - 26) * 0.5), 18, INK, true)
		x += s + 44.0

## 一块同族木牌：木纹 + 底缘接触阴影，稍微转一点角度，读成「摆在那儿的物件」
## contact=true：压在墙面上的牌要有一道贴着底边的紧影 + 更宽的柔影，否则读成浮层贴图
## desat≥0：去饱和（Rec.601 灰混），墙面上的牌比手牌钝一档，不跟手牌抢
func _plate(parent: Control, rect: Rect2, rot: float, contact := false, desat := -1.0, face := 1.0) -> Control:
	var holder := Control.new()
	holder.position = rect.position
	holder.size = rect.size
	holder.pivot_offset = rect.size * 0.5
	holder.rotation_degrees = rot
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	_radial_xy(holder, Vector2(rect.size.x * 0.52, rect.size.y + 12.0),
		Vector2(rect.size.x * 0.56, rect.size.y * 0.30 + 10.0), Color(0, 0, 0, 0.30))
	if contact:
		# 接触影：贴着底边的一小片椭影（只在这块牌宽度内、十几像素就散掉）
		_radial_xy(holder, Vector2(rect.size.x * 0.5, rect.size.y + 2.0),
			Vector2(rect.size.x * 0.52, 12.0), Color(0, 0, 0, 0.44))
	var tr := _tex(holder, CARD2, Vector2.ZERO, rect.size)
	# face < 1：把牌面整体压暗（字是另画的，不受影响）。
	# 低于 4.5:1 下限——问题不是对比太高，是牌面太亮（一块中等灰木板压住了字）。
	# 压到 0.10–0.12，字芯保持 0.80，对比做到 ≥6:1。
	if face < 1.0:
		tr.modulate = Color(face, face, face, 1.0)
	if desat >= 0.0:
		tr.material = _desat_material(desat)
	if contact:
		# 牌面底缘压暗（板子弯进墙面），最后 1px 近黑接触线——不加硬方块
		_band(holder, Rect2(0, rect.size.y - 16, rect.size.x, 16), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.20))
		_rect(holder, Rect2(2, rect.size.y - 1, rect.size.x - 4, 1), Color(0, 0, 0, 0.26))
	return holder


## 去饱和：Rec.601 灰度 + 按 sat 混回原色。实机用同一个 shader（同一个 sat 常数），不只存在于 mock。
## 坑（11-01 18:3x 实机整屏抓出来的，两次踩都在这几行）：
##   ① canvas_item 的 fragment 入口 `COLOR` **已经是 modulate × 贴图**。原来写
##      `COLOR = vec4(mix(g, c.rgb, sat), c.a)` 用 `c = texture(...)` 重建，等于把 modulate 整个丢掉——
##      挂 shader 的那块牌压暗/调色全部失效（菌群多样性牌参数写了 0.55 却一点没变暗）。
##   ② 反过来再乘一次 `c.rgb` 又等于把贴图乘了两遍（实测牌面 p50 从 0.179 掉到 0.020，压过头 9 倍）。
## 所以正确的写法是**只以入口的 COLOR 为基准**做去饱和，不重采样、不再乘任何东西。
const DESAT_SHADER := """shader_type canvas_item;
uniform float sat = 0.82;
void fragment() {
	vec3 base = COLOR.rgb;
	float g = dot(base, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(vec3(g), base, sat), COLOR.a);
}
"""


func _desat_material(sat: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = DESAT_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("sat", sat)
	return m


## 账牌：一块钉在梁上的小木牌，两行「名称 + 数值」，没有条、没有环
func _build_ledger(page: Control) -> void:
	var pos := Vector2(96, 908)
	var sz := Vector2(430, 132)
	var holder := Control.new()
	holder.position = pos
	holder.size = sz
	holder.pivot_offset = sz * 0.5
	holder.rotation_degrees = -0.6
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(holder)
	_tex(holder, CARD, Vector2.ZERO, sz)
	var rx: float = sz.x * INSET_X
	var rw: float = sz.x * (1.0 - INSET_X * 2.0)
	var rows := [["短链脂肪酸", "0 / 24"], ["菌群多样性", "0 种"]]
	for i in rows.size():
		var ry: float = 14.0 + i * 50.0
		_carved(holder, str(rows[i][0]), Vector2(rx + 6, ry + 12), 18, INK, false)
		var val: String = str(rows[i][1])
		var f: Font = f_bold
		var vw := f.get_string_size(val, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		_carved(holder, val, Vector2(rx + rw - 6 - vw, ry + 4), 26, INK, true)


## 回合计牌：三枚小木牌排在账牌后面，当前那一枚镶暖色边（计数牌，不是进度条）
func _build_round_chips(page: Control) -> void:
	for i in 3:
		var rect := Rect2(566 + i * 62, 940, 52, 70)
		_beam_slab(page, rect, 0.62)
		_edge(page, rect, Color(0, 0, 0, 0.55), "top", 2, 4)
		_edge(page, rect, Color(1.0, 0.894, 0.706, 0.26), "bottom", 2, 4)
		if i == 1:
			_edge(page, rect.grow(-1), Color(0.95, 0.68, 0.30, 0.62), "bottom", 3, 4)
		_text_center(page, str(i + 1), rect, 26, INK if i == 1 else INK_DIM, true)


## 底部两槽（1920 设计坐标）：主次分开——主槽更大更亮，次槽收一档。
## 点击区在 meal_plan.gd 里按这两个常量建，别在两边各写一套坐标。
const PRIMARY_SLOT := Rect2(756, 872, 480, 112)
const SECONDARY_SLOT := Rect2(1276, 918, 288, 60)

var _slot_views: Dictionary = {}
var _slot_state: Dictionary = {"primary": 0, "secondary": 0}


func _build_buttons(page: Control) -> void:
	_slot_views.clear()
	_make_slot(page, "primary", PRIMARY_SLOT, true, str(state.get("primary_text", "落料 · 结算本回合")), 29)
	# 次槽可以整条不出现（结算中只剩「下一回合」，两道槽并排会诱人点错）
	if bool(state.get("secondary_visible", true)):
		_make_slot(page, "secondary", SECONDARY_SLOT, false, str(state.get("secondary_text", "继续剧情 →")), 22)


## 一个槽 = 梁面凿出来的横槽 + 刻字 + 刻出来的小图标；
## hover / 按下不重建版面，只改这个槽容器的位移与色调（重建会闪）。
func _make_slot(page: Control, key: String, r: Rect2, primary: bool, text: String, px: int) -> void:
	var holder := Control.new()
	holder.name = "Slot_%s" % key
	holder.position = r.position
	holder.size = r.size
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(holder)
	var local := Rect2(Vector2.ZERO, r.size)
	_beam_slot(holder, local, primary, r)
	# 图标占左侧一段，文字框从图标右侧起，避免压字
	var icon_w := r.size.y * 0.62
	_beam_icon(holder, "drop" if primary else "swap", Vector2(icon_w * 0.62, r.size.y * 0.5), r.size.y * 0.34, primary)
	# 次槽的字比主槽小、又是常规字重 → 抗锯齿把字芯压掉一半（实测字芯 luma 0.343 vs 主槽 0.644），
	# 观感就是「灰绿、贴槽底」。改法：字色提亮一档，不靠把字压暗来区分主次。
	var ink := INK if primary else Color("#F9EED9")
	# 按钮文字走压印（_stamp_text），不走 _text_center：
	# _text_center → _carved 是「−2px 黑影 + 1px 描边 + +2px 亮边」，24px 粗体上那两层糊成一圈软边，
	_stamp_text(holder, text, Rect2(icon_w, 0.0, r.size.x - icon_w * 1.25, r.size.y), px, ink, primary)
	# hover 才出现的内缘暖光（一圈 1px 亮边，不是发光矩形）
	var rim := Control.new()
	rim.name = "Rim"
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.visible = false
	holder.add_child(rim)
	var rim_color := Color(1.0, 0.82, 0.48, 0.55) if primary else Color(0.82, 0.88, 1.0, 0.40)
	_edge(rim, Rect2(Vector2.ZERO, r.size), rim_color, "top", 1, 2)
	_edge(rim, Rect2(Vector2.ZERO, r.size), rim_color, "bottom", 1, 2)
	_edge(rim, Rect2(Vector2.ZERO, r.size), rim_color, "left", 1, 2)
	_edge(rim, Rect2(Vector2.ZERO, r.size), rim_color, "right", 1, 2)
	_slot_state[key] = 0
	_slot_views[key] = {"node": holder, "rim": rim, "base_y": r.position.y}


## 0 = 静止 / 1 = hover / 2 = 按下。实机由 meal_plan.gd 的点击区事件驱动。
func set_slot_state(key: String, st: int) -> void:
	var v: Dictionary = _slot_views.get(key, {})
	if v.is_empty() or int(_slot_state.get(key, 0)) == st:
		return
	_slot_state[key] = st
	var node: Control = v["node"]
	node.position.y = float(v["base_y"]) + (2.0 if st == 2 else 0.0)
	if st == 0:
		node.modulate = Color(1, 1, 1, 1)
	elif st == 1:
		node.modulate = Color(1.14, 1.10, 1.02, 1)
	else:
		node.modulate = Color(0.88, 0.86, 0.84, 1)
	(v["rim"] as Control).visible = st != 0


## 探针读现算值：两槽的位移、色调、rim 是否可见
func slot_debug() -> Dictionary:
	var out: Dictionary = {}
	for key in _slot_views.keys():
		var v: Dictionary = _slot_views[key]
		var node: Control = v["node"]
		out[key] = {
			"state": int(_slot_state.get(key, 0)),
			"y": node.position.y,
			"base_y": float(v["base_y"]),
			"modulate": node.modulate,
			"rim": (v["rim"] as Control).visible,
		}
	return out


## 刻出来的小图标：先压一道上缘阴影、再垫一道下唇受光，最后叠主体色——
## 和刻字同一套光（光从左上来），所以它读成「凿在梁上」，不是贴上去的图标。
func _beam_icon(holder: Control, kind: String, center: Vector2, s: float, primary: bool) -> void:
	var shapes: Array[PackedVector2Array] = []
	if kind == "drop":
		# 落料：一根短杆 + 向下的箭头（箭在下方，才读成「落」；箭在上会读成漏斗）
		shapes.append(PackedVector2Array([
			center + Vector2(-s * 0.20, -s * 0.90), center + Vector2(s * 0.20, -s * 0.90),
			center + Vector2(s * 0.20, s * 0.12), center + Vector2(-s * 0.20, s * 0.12)]))
		shapes.append(PackedVector2Array([
			center + Vector2(-s * 0.62, s * 0.10), center + Vector2(s * 0.62, s * 0.10),
			center + Vector2(0.0, s * 0.92)]))
	else:
		# 重抽：一左一右两个反向箭头（上下错开，才读成「换」，不会并成一个三角）
		shapes.append(PackedVector2Array([
			center + Vector2(s * 0.12, -s * 0.72), center + Vector2(s * 0.12, -s * 0.16),
			center + Vector2(-s * 0.80, -s * 0.44)]))
		shapes.append(PackedVector2Array([
			center + Vector2(-s * 0.12, s * 0.16), center + Vector2(-s * 0.12, s * 0.72),
			center + Vector2(s * 0.80, s * 0.44)]))
	# 凿刻做法（与刻字同一套光：光从左上来）——不是平涂亮色：
	#   ① 主体 = 凹进去的暗膛
	#   ② 朝下 / 朝右的边 = 受光（下唇与内壁右壁见光）
	#   ③ 朝上 / 朝左的边 = 内阴影
	# 11-01 17:5x：上一版只给「朝下的边」上光，竖边被跳过 → 箭杆左壁、斜壁全是平涂，
	# 读起来仍是贴上去的剪影。这一版**每一段边都有处理**：竖边按左右分光暗。
	var body := Color(0.13, 0.09, 0.06, 0.86) if primary else Color(0.20, 0.22, 0.29, 0.90)
	var lip := Color(1.0, 0.88, 0.66, 0.66) if primary else Color(0.86, 0.91, 1.0, 0.82)
	var shade := Color(0, 0, 0, 0.72)
	for sh in shapes:
		var poly := Polygon2D.new()
		poly.polygon = sh
		poly.color = body
		holder.add_child(poly)
		for i in sh.size():
			var a: Vector2 = sh[i]
			var b: Vector2 = sh[(i + 1) % sh.size()]
			# 光从左上来。凹膛里「看得见的那面壁」朝向膛心：右上壁背光、右下壁见光。
			# 所以按「孔洞外法线」判：法线朝右下（x+y>0）= 受光，朝左上 = 吃影。
			# 上一版只处理水平边、竖边直接跳过，箭杆左壁与右侧斜壁就成了平涂。
			var d := b - a
			var nrm := Vector2(d.y, -d.x)
			var lit := (nrm.x + nrm.y) > 0.0
			var line := Line2D.new()
			line.points = PackedVector2Array([a, b])
			line.width = 1.5
			line.default_color = lip if lit else shade
			line.antialiased = true
			holder.add_child(line)
		# 膛口一圈极淡的暖灰提亮：让凹膛的边缘“有壁”，不是一块黑片
		var rim := Line2D.new()
		rim.points = sh
		rim.closed = true
		rim.width = 0.8
		rim.default_color = Color(1.0, 0.86, 0.62, 0.14) if primary else Color(0.85, 0.90, 1.0, 0.16)
		rim.antialiased = true
		holder.add_child(rim)


## 梁面横槽（按钮）：外缘 AO 给厚度、槽底是同根梁的木纹压暗、内缘上影下光。
## 主次只用「槽深 + 内缘色温」区分：主槽更深、内缘暖光；次槽浅一档、内缘冷白。不靠位移。
## atlas_r：梁贴图上取样用的**页面绝对矩形**（槽放进 holder 后，r 是局部坐标，
## 但木纹必须取梁上这一段，所以两个矩形分开传；不传就当 r 用）。
func _beam_slot(parent: Control, r: Rect2, primary: bool, atlas_r := Rect2()) -> void:
	var ar := atlas_r if atlas_r.size.x > 0.0 else r
	# ① 外缘 AO：三层由内到外递减——是「洞口周围的暗」，不是一圈描边（一圈黑边会读成描边）
	_ring(parent, Rect2(r.position - Vector2(SLOT_AO - 1.0, SLOT_AO - 1.0), r.size + Vector2(SLOT_AO - 1.0, SLOT_AO - 1.0) * 2.0),
		Color(0, 0, 0, 0.40), 2)
	_ring(parent, Rect2(r.position - Vector2(SLOT_AO, SLOT_AO), r.size + Vector2(SLOT_AO, SLOT_AO) * 2.0),
		Color(0, 0, 0, 0.20), 3)
	_ring(parent, Rect2(r.position - Vector2(SLOT_AO * 2.0, SLOT_AO * 2.0), r.size + Vector2(SLOT_AO, SLOT_AO) * 4.0),
		Color(0, 0, 0, 0.09), 4)
	# ② 槽底：同一根梁、同一位置的木纹压暗 → 木纹还在，只是落进槽里
	# 采样区改成贴图上的**干净木段**（避开 x≈48/752/1408 三道铁箍与 x≈1024 的木节），
	# 槽底就只剩木纹，不再有“铆钉卡在按钮里”。
	var src := _load_tex(BEAM2)
	if src != null:
		var kx := float(src.get_width()) / float(W)
		var ky := float(src.get_height()) / 400.0
		var band_x := 130.0 if primary else 1150.0
		var at := AtlasTexture.new()
		at.atlas = src
		at.region = Rect2(band_x, (ar.position.y - 800.0) * ky, ar.size.x * kx, ar.size.y * ky)
		var tr := TextureRect.new()
		tr.texture = at
		tr.position = r.position
		tr.size = r.size
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.modulate = Color(0.50, 0.46, 0.42) if primary else Color(0.66, 0.63, 0.59)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(tr)
	# ③ 内缘：上缘一道带渐变的落影（硬黑条会切出一个假边），左右各 2px，槽底最后 1px 是高光
	_band(parent, Rect2(r.position.x, r.position.y, r.size.x, 16.0),
		Color(0, 0, 0, 0.52 if primary else 0.40), Color(0, 0, 0, 0.0))
	_edge(parent, r, Color(0, 0, 0, 0.30), "left", 2, 2)
	_edge(parent, r, Color(0, 0, 0, 0.30), "right", 2, 2)
	_rect(parent, Rect2(r.position.x + 1.0, r.end.y - 1.0, r.size.x - 2.0, 1.0),
		Color(1.0, 0.80, 0.48, 0.66) if primary else Color(0.78, 0.86, 1.0, 0.46))


# ── 手牌 ──────────────────────────────────────────────────────
func _build_card(page: Control, c: Dictionary) -> void:
	var pos: Vector2 = c["pos"]
	var sz: Vector2 = c["size"]
	var holder := Control.new()
	holder.position = pos
	holder.size = sz
	holder.pivot_offset = sz * 0.5
	holder.rotation_degrees = float(c["rot"])
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(holder)

	var card := _tex(holder, CARD2, Vector2.ZERO, sz)
	card.modulate = c["tint"]

	var rx: float = sz.x * INSET_X
	var rw: float = sz.x * (1.0 - INSET_X * 2.0)      # = 牌宽 78%
	var ry: float = sz.y * INSET_Y
	var rh: float = sz.y * (1.0 - INSET_Y * 2.0)

	var name_h: float = rh * BAND_NAME
	var gap: float = rh * BAND_GAP
	var img_h: float = rh * BAND_IMG
	var stat_h: float = rh * BAND_STAT

	# ① 名称：直接刻在牌面凹槽上段，不加任何框
	var name_rect := Rect2(rx, ry, rw, name_h)
	_text_center(holder, str(c["name"]), name_rect, int(c["name_px"]), INK, true)

	# ② 食材图：只落在凹槽内，横向居中；垫一层柔和暗影（不是硬方块），让琥珀/油滴读得出
	var img_rect := Rect2(rx, ry + name_h + gap, rw, img_h)
	_radial(holder, img_rect.position + img_rect.size * 0.5, maxf(img_rect.size.x, img_rect.size.y) * 0.62,
		Color(0, 0, 0, 0.38))
	_fit_texture(holder, FOOD_DIR + str(c["food"]), img_rect)

	# ③ 属性：刻在凹槽内底边上方，居中
	var stat_rect := Rect2(rx, ry + name_h + gap + img_h + gap, rw, stat_h)
	# 先凿一条深色凹槽底、下唇留一道受光，再把字号从 16 下限提到 21。
	var groove := Rect2(rx + rw * 0.05, stat_rect.position.y - 3.0, rw * 0.90, stat_rect.size.y + 6.0)
	_panel(holder, groove, Color(0.055, 0.038, 0.028, 0.62), 2)
	_rect(holder, Rect2(groove.position.x + 1.0, groove.end.y - 2.0, groove.size.x - 2.0, 1.0),
		Color(1.0, 0.86, 0.62, 0.26))
	_text_center(holder, str(c["stat"]), stat_rect, 21, INK, false)


func _fit_texture(parent: Control, path: String, box: Rect2) -> void:
	var tex := _load_tex(path)
	if tex == null:
		return
	var ts := Vector2(tex.get_width(), tex.get_height())
	var k: float = minf((box.size.x * 0.92) / ts.x, (box.size.y * 0.96) / ts.y)
	var s := ts * k
	var tr := TextureRect.new()
	tr.texture = tex
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.size = s
	tr.position = box.position + (box.size - s) * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


# ── 梁上构件 ──────────────────────────────────────────────────
## 回合信息：一行刻字直接刻在梁上，不铺底板、不摆看不懂的点
func _build_round_slot(page: Control) -> void:
	_carved(page, "第 2 / 3 回合 · 酸 12 / 20 · 已选 2 / 2", Vector2(140, 942), 24, INK, true)


## 压印字（按钮专用）：**不用 _carved**。
## _carved 是「上缘 −2px 黑影 + 下缘 +2px 亮边 + 1px 描边」，24px 粗体上那层黑影会连成一圈软边，
## 压印的读法是「凿进槽里」而不是「浮在槽上」：先刻入一层暗色（+1y，字母落进木头的暗边），
## 再在 +2y 留 1px 受光亮边，字本身不描边、不投影。
func _stamp_text(parent: Control, text: String, box: Rect2, px: int, color: Color, bold: bool) -> void:
	var f: Font = f_bold if bold else f_reg
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var asc := f.get_ascent(px)
	var desc := f.get_descent(px)
	var p := Vector2(box.position.x + (box.size.x - tw) * 0.5,
		box.position.y + (box.size.y - (asc + desc)) * 0.5)
	# 同样收成**一个 Label**（原来三层叠：暗边 + 亮边 + 字面，门禁按最暗那层判红）。
	# 压印的读法保住：暗边压进 Label 自己的投影（+1y），分离靠 1px 描边。
	var l := Label.new()
	l.text = text
	l.position = p
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.78))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("outline_size", OUTLINE_W)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	parent.add_child(l)


# ── 基础件 ────────────────────────────────────────────────────
## 凿槽：不铺任何底板，只在木料上凿出一条「上缘暗线 + 下缘受光线」。
## 底板一律用「同一块料压暗」会露出取样边界，反而变成贴上去的方块——不用。
func _slot(parent: Control, rect: Rect2, radius: int) -> void:
	_edge(parent, rect, Color(0, 0, 0, 0.52), "top", 2, radius)
	_edge(parent, rect, Color(1.0, 0.894, 0.706, 0.24), "bottom", 2, radius)


## 闭合框线（四边同时画）：用于槽口外缘那种「一圈」的 AO，单边 _edge 做不到
func _ring(parent: Control, rect: Rect2, color: Color, width: int) -> void:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(2)
	sb.border_color = color
	sb.border_width_top = width
	sb.border_width_bottom = width
	sb.border_width_left = width
	sb.border_width_right = width
	p.add_theme_stylebox_override("panel", sb)
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)


func _edge(parent: Control, rect: Rect2, color: Color, side: String, width: int, radius: int) -> void:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(radius)
	sb.border_color = color
	match side:
		"top":
			sb.border_width_top = width
		"bottom":
			sb.border_width_bottom = width
		"left":
			sb.border_width_left = width
		"right":
			sb.border_width_right = width
	p.add_theme_stylebox_override("panel", sb)
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)


## 从木梁贴图上切一块同材质的板：计牌保留木纹，不是涂一块深色方块
func _beam_slab(parent: Control, rect: Rect2, brightness: float) -> void:
	var src := _load_tex(BEAM)
	if src == null:
		return
	var kx := float(src.get_width()) / float(W)
	var ky := float(src.get_height()) / BEAM_H
	var at := AtlasTexture.new()
	at.atlas = src
	at.region = Rect2(rect.position.x * kx, (rect.position.y - BEAM_Y) * ky, rect.size.x * kx, rect.size.y * ky)
	var tr := TextureRect.new()
	tr.texture = at
	tr.position = rect.position
	tr.size = rect.size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.modulate = Color(brightness, brightness, brightness, 1.0)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


func _panel(parent: Control, rect: Rect2, color: Color, radius: int) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	p.add_theme_stylebox_override("panel", sb)
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _rect(parent: Control, rect: Rect2, color: Color) -> void:
	var r := ColorRect.new()
	r.color = color
	r.position = rect.position
	r.size = rect.size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _text_center(parent: Control, text: String, box: Rect2, px: int, color: Color, bold: bool) -> void:
	var f: Font = f_bold if bold else f_reg
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var asc := f.get_ascent(px)
	var desc := f.get_descent(px)
	var p := Vector2(box.position.x + (box.size.x - tw) * 0.5, box.position.y + (box.size.y - (asc + desc)) * 0.5)
	_carved(parent, text, p, px, color, bold)


## 刻字（阴刻）：**一个 Label 画完**。
## 11-01 19:0x：这里原来是三层 Label 叠（−2y 黑影 + +2y 亮边 + 字面），
## 排版门禁把前两层当成「无描边文字」，实测对比 1.1–2.7:1 全判红——读到的不是字本色，
## 是三层里最暗那层；1× 下三层还会糊成一圈软边。改成把阴刻压进 Label 自己的
## 描边 + 投影：一个控件只出现一次文字，门禁读到的就是字本色。
func _carved(parent: Control, text: String, pos: Vector2, size_px: int, color: Color, bold := false) -> void:
	var f: Font = f_bold if bold else f_reg
	var l := Label.new()
	l.text = text
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", OUTLINE_W)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_color_override("font_shadow_color", SHADOW)
	l.add_theme_constant_override("shadow_offset_x", int(SHADOW_OFF.x))
	l.add_theme_constant_override("shadow_offset_y", int(SHADOW_OFF.y))
	parent.add_child(l)


func _tex(parent: Control, path: String, pos: Vector2, ssize: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = _load_tex(path)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.position = pos
	tr.size = ssize
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr


func _band(parent: Control, rect: Rect2, top: Color, bottom: Color) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([top, bottom])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.0, 0.0)
	gt.fill_to = Vector2(0.0, 1.0)
	gt.width = 8
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.position = rect.position
	tr.size = rect.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


## 椭圆径向影：同一条渐变，横向纵向分开拉伸——落影是「贴着物件底部的一小片」，不是一个大黑圆
func _radial_xy(parent: Control, center: Vector2, rsize: Vector2, color: Color) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([color, Color(color.r, color.g, color.b, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.size = rsize * 2.0
	tr.position = center - rsize
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


func _radial(parent: Control, center: Vector2, radius: float, color: Color) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([color, Color(color.r, color.g, color.b, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.size = Vector2(radius * 2.0, radius * 2.0)
	tr.position = center - Vector2(radius, radius)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


## 贴图一律走 ResourceLoader。
## ProjectSettings.globalize_path + Image.load_from_file —— 只在编辑器里成立。
## 导出包里 png 已被导入成 .ctex 打进 exe（实测 exe 里有 .godot/imported/wip_card_plaque_v2.png-<hash>.ctex，
## 没有裸 png），globalize_path 得到的磁盘路径在玩家机器上根本不存在 →
## 背景、牌面、食材图、吊灯、木梁全部静默变 null，只剩名字和数值浮在城市底图上。
func _load_tex(res_path: String) -> Texture2D:
	if not ResourceLoader.exists(res_path):
		print("MEAL missing texture: ", res_path)
		return null
	var tex := ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		print("MEAL load failed: ", res_path)
	return tex
