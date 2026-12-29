class_name ActionAdapter
extends RefCounted
## 剧本 action 契约 → 互动组件数据的适配层。
##
## 背景：策划 v2.1 数据用「action + 顶层 matches/hotspots 段」描述互动，
## 引擎组件（LinkMatchPanel / HotspotLayer）吃的是另一套形状，两者不同：
##
##   剧本 matches[id] = {title, items:[顺序表], hint, on_done, on_fail_hint}
##      → 组件 link_match = {prompt, pairs:[{left,right}], hint}
##      items 是「链上顺序」，相邻两项连一条线，所以 pairs = items[i] → items[i+1]
##
##   剧本 hotspots[id] = {points:[{id, x, y, r, text}]}（x/y/r 为 0-1 归一化）
##      → 组件 hotspots = [{id, rect:[x,y,w,h], label, text, required}]
##      归一化圆心 + 半径换算到 1280×720 设计分辨率下的像素矩形
##
## 所有函数都是纯函数，headless 自检可直接测。

## 设计分辨率（project.godot viewport 1280×720，窗口靠 stretch 放大）
const DESIGN_SIZE := Vector2(1280, 720)
## 热点最小半径（像素）：太小点不中，也无法承载交互反馈
const MIN_RADIUS := 26.0


## items 顺序表 → 相邻两项的 pairs（链式连接）
static func match_to_pairs(items: Array) -> Array:
	var pairs: Array = []
	for i in range(items.size() - 1):
		pairs.append({
			"left": str(items[i]),
			"right": str(items[i + 1]),
		})
	return pairs


## matches[id] → LinkMatchPanel.setup() 的数据；数据不成立时返回空字典（调用方退回 fallback_choices）
static func match_to_link_data(spec: Dictionary) -> Dictionary:
	if spec.is_empty():
		return {}
	var raw_items: Variant = spec.get("items", [])
	if typeof(raw_items) != TYPE_ARRAY:
		return {}
	var pairs := match_to_pairs(raw_items)
	if pairs.is_empty():
		return {}
	return {
		"prompt": str(spec.get("title", "把顺序连起来")),
		"pairs": pairs,
		# hint 是「怎么连」的常驻说明，fail_hint 只在连错时追加上去（别把纠错话术当开场白）
		"hint": str(spec.get("hint", "")),
		"fail_hint": str(spec.get("on_fail_hint", "")),
		"on_done": str(spec.get("on_done", "")),
	}


## hotspots[id].points → HotspotLayer.setup() 的数据
static func hotspot_points_to_spots(points: Array, view: Vector2 = DESIGN_SIZE) -> Array:
	var spots: Array = []
	for raw in points:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var point: Dictionary = raw
		var spot_id := str(point.get("id", ""))
		if spot_id == "":
			continue
		var cx := float(point.get("x", 0.5)) * view.x
		var cy := float(point.get("y", 0.5)) * view.y
		var radius: float = maxf(MIN_RADIUS, float(point.get("r", 0.06)) * view.x)
		spots.append({
			"id": spot_id,
			"rect": [cx - radius, cy - radius, radius * 2.0, radius * 2.0],
			"label": short_label(str(point.get("label", "")), str(point.get("text", ""))),
			"text": str(point.get("text", "")),
			"required": bool(point.get("required", true)),
			"on_click": point.get("on_click", {}),
		})
	return spots


## hotspots[id] → 热点层数据；数据不成立时返回空字典
static func hotspot_to_layer_data(spec: Dictionary, view: Vector2 = DESIGN_SIZE) -> Dictionary:
	if spec.is_empty():
		return {}
	var raw_points: Variant = spec.get("points", [])
	if typeof(raw_points) != TYPE_ARRAY:
		return {}
	var spots := hotspot_points_to_spots(raw_points, view)
	if spots.is_empty():
		return {}
	return {
		"spots": spots,
		"on_done": str(spec.get("on_done", "")),
	}


## 热点标签牌文字：优先 label；没有就从台词里取「：」后面的前 8 字，完整台词点开后用气泡显示
static func short_label(label: String, text: String = "") -> String:
	var out := label.strip_edges()
	if out != "":
		return out
	out = text.strip_edges()
	var cut := out.find("：")
	if cut >= 0 and cut + 1 < out.length():
		out = out.substr(cut + 1).strip_edges()
	if out.length() > 8:
		out = out.substr(0, 8) + "…"
	return out if out != "" else "查看"
