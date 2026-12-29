extends Node
## UI 设计系统 landings（autoload）：把 docs/UI设计系统-v1.md 的 token 收在一处。
## 说明：主题以 project.godot 的 main_theme.tres 为准（运行时整包覆盖会把面板压成纯黑），
## 这里只提供 token 常量与样式构建函数，供逐屏迁移/测试断言取用；main_theme.tres 里的
## CTA（AccentButton）已按系统 §6.4 改成「表面填充 + LINE 描边 + 有益绿文字」。

const BASE_THEME := "res://assets/theme/main_theme.tres"

## 五类颜色（§3）
const BG := Color("#070C16")
const SURFACE := Color("#0E1A36")
const SURFACE_ALPHA := 0.82
const LINE := Color("#24365C")
const TEXT := Color("#ECEFF1")
const TEXT_MUTED := Color("#8FA3B8")
const ACCENT_GOOD := Color("#B8E62E")
const ACCENT_INFO := Color("#4EC9E8")
const ACCENT_WARN := Color("#FFD54F")
const ACCENT_BAD := Color("#E85C8A")

## 四档字号（§2）
const FONT_TITLE := 40
const FONT_PANEL := 26
const FONT_BODY := 22
const FONT_SMALL := 16

## 四档圆角（§1）
const RADIUS_PANEL := 16
const RADIUS_BUTTON := 10
const RADIUS_PILL := 999
const RADIUS_PORTRAIT := 12

## 动效时长（§5）
const DURATION_PANEL := 0.16
const DURATION_HOVER := 0.09
const DURATION_TRANSITION := 0.20


func _ready() -> void:
	# 只做一次自检式构建，确认 token 能生成合法 Theme（真正的样式以 .tres 为准）
	var preview := build_theme()
	if preview == null:
		push_warning("[UITheme] token 构建失败")


## 按 token 构建一份 Theme（不挂到场景树，供测试/导出/将来整包迁移用）
func build_theme() -> Theme:
	var base: Theme = load(BASE_THEME)
	var theme: Theme = base.duplicate(true) if base != null else Theme.new()
	theme.set_stylebox("normal", "Button", button_style(1.0, LINE, 1))
	theme.set_stylebox("hover", "Button", button_style(1.08, LINE, 1))
	theme.set_stylebox("pressed", "Button", button_style(0.92, LINE, 1))
	var focus := button_style(0.0, ACCENT_WARN, 2, 1.0)
	focus.bg_color = Color(0, 0, 0, 0)
	theme.set_stylebox("focus", "Button", focus)
	theme.set_stylebox("disabled", "Button", button_style(1.0, LINE, 1, 0.4))
	theme.set_font_size("font_size", "Button", FONT_BODY)
	theme.set_color("font_color", "Button", TEXT)
	# CTA：表面填充 + LINE 描边 + 有益绿文字（§6.4 禁止强调色做填充）
	theme.set_type_variation("AccentButton", "Button")
	theme.set_stylebox("normal", "AccentButton", button_style(1.0, LINE, 1))
	theme.set_stylebox("hover", "AccentButton", button_style(1.08, LINE, 1))
	theme.set_stylebox("pressed", "AccentButton", button_style(0.92, LINE, 1))
	theme.set_stylebox("disabled", "AccentButton", button_style(1.0, LINE, 1, 0.4))
	theme.set_color("font_color", "AccentButton", ACCENT_GOOD)
	theme.set_color("font_hover_color", "AccentButton", ACCENT_GOOD)
	theme.set_color("font_pressed_color", "AccentButton", ACCENT_GOOD)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(SURFACE.r, SURFACE.g, SURFACE.b, SURFACE_ALPHA)
	panel.border_color = LINE
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(RADIUS_PANEL)
	panel.content_margin_left = 24.0
	panel.content_margin_right = 24.0
	panel.content_margin_top = 24.0
	panel.content_margin_bottom = 24.0
	theme.set_stylebox("panel", "Panel", panel)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_font_size("font_size", "Label", FONT_BODY)
	theme.set_color("font_color", "Label", TEXT)
	return theme


## 按钮五态样式（主按钮高 56：上下 16 + 正文 22）
func button_style(brightness: float, border: Color, border_width: int, alpha: float = SURFACE_ALPHA) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	var bg := SURFACE
	if brightness != 1.0:
		bg = Color(
			clampf(SURFACE.r * brightness, 0.0, 1.0),
			clampf(SURFACE.g * brightness, 0.0, 1.0),
			clampf(SURFACE.b * brightness, 0.0, 1.0))
	style.bg_color = Color(bg.r, bg.g, bg.b, alpha)
	style.border_color = Color(border.r, border.g, border.b, alpha)
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(RADIUS_BUTTON)
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 16.0
	style.content_margin_bottom = 16.0
	return style


func title_font() -> int:
	return FONT_TITLE


func panel_font() -> int:
	return FONT_PANEL


func body_font() -> int:
	return FONT_BODY


func small_font() -> int:
	return FONT_SMALL
