class_name TypewriterLabel
extends RichTextLabel
## 打字机文本：逐字显示、标点自动停顿、点击/空格立即显示全文。
## 中文按「字符」推进（visible_characters），bbcode 不影响计数。

signal typing_finished()

@export var chars_per_second: float = 30.0
@export var punctuation_pause: float = 0.10

const PAUSE_CHARS := "，。！？；：、…—,.!?;:"

var _typing := false
var _accum := 0.0
var _pause := 0.0
var _total := 0
var _parsed := ""


func _ready() -> void:
	bbcode_enabled = true
	scroll_active = false
	visible_characters = 0
	set_process(false)


func play(new_text: String) -> void:
	text = new_text
	_parsed = get_parsed_text()
	_total = _parsed.length()
	_accum = 0.0
	_pause = 0.0
	visible_characters = 0
	# 新一句开头清零节流：不清的话上一句的计数会带过来，新句子第一个字就「哑」
	AudioManager.reset_type_tick()
	_typing = true
	set_process(true)
	if _total <= 0:
		_finish()


func is_typing() -> bool:
	return _typing


## 立即显示全文（玩家跳过打字动画）
func finish() -> void:
	if _typing:
		_finish()


func _process(delta: float) -> void:
	if not _typing:
		return
	if _pause > 0.0:
		_pause = maxf(_pause - delta, 0.0)
		return
	_accum += delta * chars_per_second
	while _accum >= 1.0:
		_accum -= 1.0
		var next_index := visible_characters + 1
		visible_characters = next_index
		# 每 2–3 字一次按键声（节流在 AudioManager 里做，这里只管报进度）。
		# 不挂在 visible_characters 的 setter 上：玩家跳过时 finish() 会把它一把拉到 −1，
		# 挂在 setter 上会瞬间炸出一串音。
		AudioManager.play_type_tick_at(next_index)
		if next_index >= _total:
			_finish()
			return
		if PAUSE_CHARS.contains(_parsed.substr(next_index - 1, 1)):
			_pause = punctuation_pause
			return


func _finish() -> void:
	_typing = false
	set_process(false)
	visible_characters = -1
	typing_finished.emit()
