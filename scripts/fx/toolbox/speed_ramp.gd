extends RefCounted
## 转场库 ①：速度斜坡（时间重映射）
##
## 不是「简单加速」：推镜 1× → 3× → 1×，且加速段用 EASE_OUT、减速段用 EASE_IN
## （出去的加速度比进来快一点，观感才「甩」得出去又稳稳刹住）。
##
## 两种用法：
##   1) 引擎内直接驱动：每帧 speed_at(播放进度) → 源时间的推进量
##   2) 交给剪辑软件：先 bake_table(24) 打表，把归一化源时间抄成关键帧
##
## 参数全是秒/倍速，输出归一化 [0,1]。

const EASE_GAMMA := 1.0

var speed_start := 1.0
var speed_peak := 3.0
var speed_end := 1.0
var ramp_in_ratio := 0.30      # 加速段占总时长比例
var ramp_out_ratio := 0.30     # 减速段

var _table: PackedFloat32Array = PackedFloat32Array()
var _table_steps := 0


static func ease_out_cubic(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


static func ease_in_cubic(x: float) -> float:
	return x * x * x


## u = 输出时间轴上的归一化位置 [0,1] → 该瞬间的瞬时倍速
func speed_at(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	if u < ramp_in_ratio and ramp_in_ratio > 0.0:
		return lerpf(speed_start, speed_peak, ease_out_cubic(u / ramp_in_ratio))
	var out_from := 1.0 - ramp_out_ratio
	if u > out_from and ramp_out_ratio > 0.0:
		return lerpf(speed_peak, speed_end, ease_in_cubic((u - out_from) / ramp_out_ratio))
	return speed_peak


## 归一化源时间：dt 源 = speed × dt 输出，再除以总源时间做归一
func source_time_at(u: float, steps: int = 64) -> float:
	u = clampf(u, 0.0, 1.0)
	if steps <= 0:
		return u
	var acc := 0.0
	var du := u / float(steps)
	for i in steps:
		acc += speed_at(du * (float(i) + 0.5)) * du
	var total := 0.0
	for i in steps:
		total += speed_at(du * (float(i) + 0.5)) * du  # 占位，下面用满程归一
	total = _full_integral(steps)
	return acc / maxf(total, 0.0001)


func _full_integral(steps: int) -> float:
	var acc := 0.0
	var du := 1.0 / float(steps)
	for i in steps:
		acc += speed_at(du * (float(i) + 0.5)) * du
	return acc


## 打表：返回 steps+1 个归一化源时间，直接抄进剪辑软件当「速度曲线」关键帧
func bake_table(steps: int = 24) -> PackedFloat32Array:
	steps = maxi(steps, 2)
	var out := PackedFloat32Array()
	out.resize(steps + 1)
	var total := _full_integral(256)
	var acc := 0.0
	out[0] = 0.0
	var prev_u := 0.0
	for i in range(1, steps + 1):
		var u := float(i) / float(steps)
		var sub := 16
		var du := (u - prev_u) / float(sub)
		for k in sub:
			acc += speed_at(prev_u + du * (float(k) + 0.5)) * du
		prev_u = u
		out[i] = acc / maxf(total, 0.0001)
	return out


## 推镜版本：镜头 scale 随同一个 u 变化（1.0 → 1.0+push 再回来），给「推镜 1×→3×→1×」用
func scale_at(u: float, push: float = 0.08) -> float:
	return 1.0 + push * source_time_at(u)


func describe() -> String:
	return "speed %.2f→%.2f→%.2f  in %.0f%% / out %.0f%%" % [
		speed_start, speed_peak, speed_end, ramp_in_ratio * 100.0, ramp_out_ratio * 100.0]
