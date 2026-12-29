extends "res://scripts/cutscene/cutscene_player.gd"
## P0 · 开场前导（6 s）
##
## 契约 §3 P0：首帧黑场 #0B141F（与前一段同色）→ 淡入 prologue_night_silhouette_v3 →
## 0–1.0s 镜头不动（黑场淡入要接得上）→ 1.0–6.0s 推 1.00→1.05 → 交棒 Opening.tscn。
## 末帧停在 1.05：Opening 的 Ken Burns 从 1.06 起，差 1% 在 0.35s 淡出里看不出来。
##
## 场景：scenes/cutscene/CutP0Prologue.tscn（参数也写在那里，这里只放 P0 特有的镜头曲线）。

const T_HOLD := 1.0        # 镜头静止段
const T_BLACK_HOLD := 0.18 # 黑场纯 #0B141F 的保持段（首帧判据要求满屏就是那个色）
const T_FADE_IN := 0.6     # 黑场淡入


func _ready() -> void:
	super._ready()
	#   opening_target == "story" → 新游戏进第一章；否则（重看）回标题。
	# 所以 next_path 绝不指向 Opening.tscn——那就是把 6s 前导叠成 12s 的那种错。
	next_path = SceneRouter.STORY if GameState.opening_target == "story" else SceneRouter.TITLE
	# 首帧必须是 #0B141F 满屏：底图已经在下面铺好了，用黑场层盖住、保持 0.18s 再淡开
	black.color = Color(END_COLOR.r, END_COLOR.g, END_COLOR.b, 1.0)
	if not _reduce:
		var tw := _tw()
		tw.tween_interval(T_BLACK_HOLD)
		tw.tween_property(black, "color:a", 0.0, T_FADE_IN).set_trans(Tween.TRANS_SINE)


## 0–1.0s 保持 scale 1.00 不动，之后才推
func _camera_progress(t: float) -> float:
	if _dur <= T_HOLD + 0.01:
		return clampf(t / maxf(_dur, 0.01), 0.0, 1.0)
	if t <= T_HOLD:
		return 0.0
	return clampf((t - T_HOLD) / (_dur - T_HOLD), 0.0, 1.0)
