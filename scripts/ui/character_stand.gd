class_name CharacterStand
extends Control
## 剧情立绘站位（UI v3 · 抠图立绘 + 多姿态）
## 接口：setup(character_id, poses) → set_pose("idle"/"talk"/"command") → set_speaking(bool)
## 规则：说话者 2px 呼吸位移并提亮；非说话者只压明度、**不压透明度**（实心站在场上）；
##       脚部出血到屏外（不留底座、不留卡片）。
##
## ⚠ 2026-11-01：动效语言升级（idle↔talk↔command 双图层过渡 + 分姿态呼吸）的规格与常量
##    见 docs/art/角色动作-动效语言-v1.md §3/§4。**本文件暂不改**——story.gd 当前有一处
##    Parse Error（`_choices_visible` 重名），窗口链路没法验证，等树绿了再按规格落代码。

const BASE_DIR := "res://assets/art/characters/"
const POSE_SUFFIX := {
	"idle": "",
	"talk": "_talk",
	"command": "_command",
}
## 读起来像双重曝光；人站在那儿不该是透明的。压暗统一由 story.gd 的 STAGE_DIM_TINT
## 在父节点上做（压明度+略降饱和），这里保持实心。
## 旧值 DIM_ALPHA := 0.55——story.gd 的注释写着「alpha 永远 1.0」，实际被这里乘成 0.55，
## 两处自相矛盾，实机看到的就是这层半透明。
const DIM_TINT := Color(1, 1, 1, 1)

var character_id := ""
var poses: Dictionary = {}       # pose → 纹理路径
var _tex: TextureRect
var _speaking := false
var _pose := "idle"
var _breath: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_tex = TextureRect.new()
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_tex)


func setup(id: String, pose_paths: Dictionary = {}) -> void:
	character_id = id
	poses = pose_paths.duplicate()
	if _tex == null:
		await ready
	set_pose("idle")


## 切姿态：优先用显式给的路径，否则按 <id><后缀>.png 探索；找不到就保持当前图
## ⚠ 存在性判定一律走 ResourceLoader.exists()，**不许用 FileAccess.file_exists()**：
##   导出包里 png 已被导入成 .godot/imported/<name>-<hash>.ctex，裸 png 不在包里 →
##   FileAccess 在编辑器里 true、在玩家机器上恒 false，立绘会整片不显示（而且一句错都不报）。
##   这条和 mealplan_view.gd 的 _load_tex 是同一个根因，全项目同规。
func set_pose(pose_name: String) -> void:
	if _tex == null:
		return
	_pose = pose_name
	var path := str(poses.get(pose_name, ""))
	if path == "":
		var suffix := str(POSE_SUFFIX.get(pose_name, ""))
		path = BASE_DIR + character_id + suffix + ".png"
		if not ResourceLoader.exists(path):
			path = BASE_DIR + character_id + ".png"
	if not ResourceLoader.exists(path):
		return
	_tex.texture = load(path)


func set_speaking(speaking: bool) -> void:
	_speaking = speaking
	if _tex == null:
		return
	_tex.modulate = DIM_TINT   # 实心：明暗交给 story.gd 的 STAGE_DIM_TINT，不在贴图上动 alpha
	if speaking:
		set_pose("talk")
		if _breath != null:
			_breath.kill()
		_breath = create_tween().set_loops()
		_breath.tween_property(_tex, "position:y", -2.0, 0.55).set_trans(Tween.TRANS_SINE)
		_breath.tween_property(_tex, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_SINE)
	else:
		if _breath != null:
			_breath.kill()
			_breath = null
		_tex.position.y = 0.0
		if _pose == "talk":
			set_pose("idle")


## 脚部出血：按目标高度把立绘下沿压到容器底部之外
func bleed(bottom_px: float = 40.0) -> void:
	if _tex == null:
		return
	_tex.offset_bottom = bottom_px
