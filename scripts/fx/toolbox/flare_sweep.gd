class_name FlareSweep
extends RefCounted
## 光晕扫过预设（宣传片叠加层用）：每 6s 一次，0.8s 走完，屏上峰值 ≤12%
##
## 参数来源：`docs/art/宣传片-动效与字排工具箱-v1.md` §3
##   flare_pos 从 −0.2 → 1.2 横穿整个画幅
##   flare_amt = sin(π·p) × 0.30，promo_film.gdshader 内部再乘 0.40 → 屏上实际 ≤12%
##
## 纯函数：只算「这一刻该给 shader 什么值」，不自己推进时间。
## 时间由调用方按帧号/片长给（`--write-movie` 固定帧率录制下逐帧可复现）。

const PERIOD := 6.0      # 每隔 6 秒一次
const DUR := 0.8         # 单次扫过用时
const POS_FROM := -0.2
const POS_TO := 1.2
const PEAK := 0.30       # 给 shader 的 amt 峰值（shader 内 ×0.40 → 屏上 12%）

## 返回 {active: bool, pos: float, amt: float}
## t：从片头/片段开始算的秒数。非激活时 pos 设 2.0（shader 里 >1.6 视为关闭）。
static func state(t: float, period: float = PERIOD, dur: float = DUR, peak: float = PEAK) -> Dictionary:
	if period <= 0.0 or dur <= 0.0:
		return {"active": false, "pos": 2.0, "amt": 0.0}
	var u := fposmod(t, period)
	if u > dur:
		return {"active": false, "pos": 2.0, "amt": 0.0}
	var p: float = u / dur
	# 位置线性推、强度正弦起落（扫过要有「进—亮—出」，不是整段恒亮）
	return {
		"active": true,
		"pos": lerpf(POS_FROM, POS_TO, p),
		"amt": sin(PI * p) * peak,
	}


## 给不擅长读字典的调用方：直接返回 [pos, amt]
static func pos_amt(t: float, period: float = PERIOD, dur: float = DUR, peak: float = PEAK) -> Vector2:
	var s := state(t, period, dur, peak)
	return Vector2(float(s["pos"]), float(s["amt"]))


## 自检：一个周期内采样，返回最大 amt 与命中次数（验收用）
static func selftest(steps: int = 240, period: float = PERIOD) -> Dictionary:
	var peak := 0.0
	var hits := 0
	for i in steps:
		var t := period * float(i) / float(steps)
		var s := state(t, period)
		if bool(s["active"]):
			hits += 1
			peak = maxf(peak, float(s["amt"]))
	return {"peak": peak, "screen_peak": peak * 0.40, "active_ratio": float(hits) / float(steps)}
