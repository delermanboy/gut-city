extends "res://scripts/cutscene/cutscene_player.gd"
## 五个结局过场共用（P4–P8）——契约 §2 第 3 条：不许真做五个场景。
##
## 由「进入结局的那一处」设好，这里不再加导出变量、不加新入口。
## 命令行 `-- --ending=ch3_scars` 只用于独立启动/录制取证，不参与游戏流程。
##
## 空字符串（老存档）不许崩：直接跳过过场交棒给 Ending.tscn，Ending 自己会兜到默认结局。

const ENDING_TEX_DIR := "res://assets/art/endings/"
const FALLBACK_ID := "ch1_end"

var ending_id := FALLBACK_ID


func _ready() -> void:
	var want := str(GameState.pending_ending_id)
	for raw in OS.get_cmdline_user_args():
		var s := str(raw)
		if s.begins_with("--ending="):
			want = s.substr("--ending=".length())

	var from_save := want != ""
	if not from_save:
		# 老存档没有这个字段：不播过场（也没有内容可播），立刻交棒，不许崩
		push_warning("[过场] pending_ending_id 为空（老存档？），跳过结局过场直接交棒")
		want = FALLBACK_ID
	ending_id = want

	var tex := ENDING_TEX_DIR + ending_id + ".png"
	if not ResourceLoader.exists(tex):
		push_warning("[过场] 结局底图不存在，退到默认结局：%s" % tex)
		ending_id = FALLBACK_ID
		tex = ENDING_TEX_DIR + ending_id + ".png"
	base_tex = tex

	# 结局要静：极缓推
	push_from = 1.00
	push_to = 1.02
	pan_px = 0.0
	lift_px = 0.0
	shake_last = 0.0
	shake_px = 0.0
	if weather_mode == "":
		weather_mode = "calm"
	# P4 雨停：雨刚停，檐上还在滴
	if ending_id == "ch1_end":
		weather_mode = "rain_stop"
		weather_intensity = 0.55
	next_path = SceneRouter.ENDING
	exit_duration = 0.2
	super._ready()
	if not from_save:
		call_deferred("skip")
