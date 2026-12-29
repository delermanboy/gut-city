extends Node
## 音频管理（autoload）：天象 → 环境音交叉淡入、UI 音效统一挂接、音量跟随设置页的 master_volume。
## 约定：所有播放器都走 Master 总线，设置页改的就是这条。

const AUDIO_DIR := "res://assets/audio/"

## 天象 → 环境音（酸雨复用油雨的底噪，地震复用洪水的）
const WEATHER_AMBIENCE := {
	"calm": "amb_calm",
	"oil_rain": "amb_oil",
	"acid_rain": "amb_oil",
	"eternal_night": "amb_oil",
	"quake": "amb_flood",
	"flood": "amb_flood",
}

## 场景默认环境音（剧情场景会按节点的 weather 再覆盖）
const SCENE_AMBIENCE := {
	"res://scenes/Title.tscn": "amb_calm",
	"res://scenes/BridgeBalance.tscn": "amb_oil",
	"res://scenes/FloodRecovery.tscn": "amb_flood",
	"res://scenes/ColonyPrototype.tscn": "amb_calm",
	"res://scenes/Chronicle.tscn": "amb_chronicle",  # 城志：墙内回荡，最轻的一层
	"res://scenes/Ending.tscn": "amb_calm",
}

## 环境音各自的目标电平（dB）。缺省 -12；城志要压到台词下面，再低 3dB。
const AMBIENCE_LEVEL := {
	"amb_chronicle": -15.0,
}

## 天象「换了一首环境音」时补一记转场音：只有真的换了才响（同一天象连着走几个节点不重复）。
## 为什么按环境音轨判、不按 weather 字符串判：oil_rain / acid_rain / eternal_night 共用 amb_oil，
## 三者互相切换时环境音根本没变，这时候再响一声转场就是假的。
## 转晴（→ amb_calm）故意不给音效：雨停靠淡出就是雨停，再加一声「云开」是画蛇添足。
const WEATHER_SFX := {
	"amb_oil": "weather_wind",    # 雨前阵风先到
	"amb_flood": "weather_quake", # 低频压来
}

## 场景入场音：跨场景那一瞬间补一记「落地」，让切场有体重。
## 只给真正需要一个「地点声」的界面挂；Title / Ending 不挂（音乐已经在说话）。
const SCENE_ENTRY_SFX := {
	"res://scenes/Chronicle.tscn": "scene_stone",    # 城志石碑：石门落定
	"res://scenes/ChapterPoints.tscn": "chapter_card", # 章末卡：低频托底 + 泛音铃
}

## 门洞风声：没有专项入场音的游戏场景，切场时补一层「风穿门缝」的换气感。
## Title / Opening / Splash 故意不在表里——那三段是品牌音与开场垫的地盘，再加风声会糊成一片。
## 与 SCENE_ENTRY_SFX 二选一（elif），不叠两层。
const DOORWIND_SCENES := [
	"res://scenes/Story.tscn",
	"res://scenes/MealPlan.tscn",
	"res://scenes/BridgeBalance.tscn",
	"res://scenes/FloodRecovery.tscn",
	"res://scenes/ColonyPrototype.tscn",
	"res://scenes/Ending.tscn",
]

## 场景叠加层（2026-11-01 补）：在环境底噪之上再挂一层「这个场景特有的持续声」，
## 只给需要「听得见地点」的界面用，剧情页不挂（台词优先）。
## 语义：底噪说明「天气」，叠加层说明「站在哪」。
const SCENE_OVERLAY := {
	"res://scenes/ColonyPrototype.tscn": "amb_bubble",  # 菌群构筑：发酵液在罐底翻
	"res://scenes/Chronicle.tscn": "amb_hum",           # 城志石碑：菌灯电流的底嗡
}

## 叠加层电平（2026-11-01 二次定档）：素材统一 −18 LUFS 之后，这两个数就是「比底噪低几 dB」。
## 底噪也是 −18 LUFS，所以 bubble −6 = 比底噪低 6dB、hum −8 = 低 8dB，实测叠加层 −24 / −26 LUFS。
## 原来是 −22 / −26，配上当时各自的素材响度，实测只有 −58 / −53 LUFS —— 玩家根本听不见，等于白做。
const OVERLAY_LEVEL := {
	"amb_bubble": -6.0,
	"amb_hum": -8.0,
}

## 场景叠加层淡入淡出：比底噪快一点，进场即定位
const OVERLAY_FADE := 0.9

## 对白闪避（duck）：Voice 总线上有信号时，叠加层自己让位，不用在「抬电平」和「不侵占对白」之间二选一。
## attack 快（对白一开口就让）、release 慢（句间不留抽搐）。作用在独立 Overlay 总线上，
## 不和玩家音量 / 淡入 tween 打架。
const DUCK_DEPTH_DB := -3.0
const DUCK_ATTACK := 0.08
const DUCK_RELEASE := 0.40

## 场景音乐：标题用标题曲；章末卡 / 科学要点滚屏 / 结局共用收尾乐
## （同名不重播，所以卡 → 滚屏 → 结局跨场景听着是连续的一首）
const SCENE_MUSIC := {
	"res://scenes/Title.tscn": "music_title",
	"res://scenes/Ending.tscn": "music_outro",
	"res://scenes/ChapterPoints.tscn": "music_outro",
}

## 音乐各自的目标电平（dB），淡入 2s 到目标
const MUSIC_LEVEL := {
	"music_title": -8.0,
	"music_outro": -12.0,
}

const SFX_FILES := {
	"click": "ui_click",
	"hover": "ui_hover",
	"error": "ui_error",
	"success": "ui_success",
	"disabled": "ui_disabled",
	"plaque": "ui_plaque",  # 城门木牌按下：木质叩击，比通用 click 重、有体感
	"page": "ui_page",      # 剧情正文推进 / 翻页：纤维摩擦，两瓣（掀 → 落）
	"confirm": "ui_confirm",  # 通用按钮「确认落定」：木槌两拍（落 → 稳），比 click 低、比 plaque 软
	# ---- 游戏性层第一批（15:52 自合成，零成本；材料=木击/气声/铃，六条同族）----
	"option_in": "sfx_option_in",        # 剧情选项出现：木轻叩 + 一口气
	"option_hover": "sfx_option_hover",  # 选项悬停：0.05s 高频轻点
	"option_pick": "sfx_option_pick",    # 选中锁定：更沉的叩击 + 金属边
	"type_tick": "sfx_type_tick",        # 打字机逐字：0.03s 干点（每 2–3 字一次）
	"chapter_card": "sfx_chapter_card",  # 章末卡出现：低频托底 + 非整数倍泛音铃
	"doorwind": "sfx_doorwind",          # 转场/门洞：风穿门缝
	# ---- 游戏性层第二批（16:2x）：补「转场无音」与「石碑无音」两处空白 ----
	# 素材全部是已入库的现成件，只做剪裁/归一，没有新合成音。
	"scene_stone": "sfx_gate",            # 城志石碑入场：石门落定一击（Bramble & Byte · CC-BY）
	"weather_wind": "sfx_wind_gust",      # 天象转油雨/酸雨/永夜：雨前阵风先到（Sharm · CC-BY）
	"weather_quake": "sfx_weather_quake", # 天象转洪水/地震：垮塌低频压来（StarNinjas · CC0 剪裁 2.0s）
	# ---- 游戏性层第二批·玩法层八条（16:4x 自合成，零成本；材料沿用第一批 木击/气声/铃）----
	# 三桥拆成两层：lever 是「我动了」（操作），三档是「它变成了什么」（结果）。
	# 合成时三档共用同一套泛音比例与衰减形状，只换基频 392/523.25/659.25 Hz（G4/C5/E5），
	# 实测频谱重心 523.8 → 743.5 → 1003.5 Hz 严格递增，所以同族但听得出三档。
	"bridge_lever": "sfx_bridge_lever",     # 铜拉杆扳动：金属轻击 + 低座落定 0.18s
	"bridge_barrier": "sfx_bridge_barrier", # 屏障桥仓位落定：G4 最沉 0.40s
	"bridge_immune": "sfx_bridge_immune",   # 免疫桥仓位落定：C5 0.40s
	"bridge_axis": "sfx_bridge_axis",       # 脑轴桥仓位落定：E5 最亮 0.40s
	"colony_up": "sfx_colony_up",           # 菌群上涨：C5→G5 两级上行 0.50s
	"colony_down": "sfx_colony_down",       # 菌群下跌：C5→F4 下行 + 闷响 0.50s
	"extinct": "sfx_extinct",               # 不可逆断代/火种熄灭：88→26Hz 沉下去 + 远处一记铃 2.50s
	"flood_impact": "sfx_flood_impact",     # 洪水压城：2ms 起音的宽频冲击 + 水声尾 1.00s
}

## 每条音效的播放电平（dB）。**层级给在这里，不烘进文件**——
## 烘进文件以后想整体提一档就得重出全部素材，而这里改一个数就行。
## 文件统一归一到 −3 dBFS 峰值，实际听感由这张表决定。
const SFX_LEVEL := {
	"option_in": -8.0,
	"option_hover": -14.0,
	"option_pick": -6.0,
	"type_tick": -22.0,
	"chapter_card": -8.0,
	"doorwind": -12.0,
	"scene_stone": -16.0,
	"weather_wind": -14.0,
	"weather_quake": -10.0,
	# 玩法层八条：拉杆压在三档之下（先听到动作、再听到结果），断代与洪水各给足分量。
	# 八条文件峰值都归一到 −3 dBFS，这里只决定层级，改整体听感改这张表就行。
	"bridge_lever": -10.0,
	"bridge_barrier": -8.0,
	"bridge_immune": -8.0,
	"bridge_axis": -8.0,
	"colony_up": -9.0,
	"colony_down": -9.0,
	"extinct": -6.0,
	"flood_impact": -4.0,
}
## 没在 SFX_LEVEL 里的键沿用播放器默认（−6 dB），保证既有音效音量不变
const SFX_DEFAULT_DB := -6.0

## 开场动画 cue → 音源：start（淡入起，7s 暖垫自消）/ card_in（字幕卡 3.7s 入）/ end（收束进下一场景）
const OPENING_CUES := {
	"start": "opening_start",
	"card_in": "opening_card_in",
	"end": "opening_end",
}

## 裁掉前 9.8ms 近乎静音 + 5ms 淡入防爆音 + 峰值归一 0.886（−1.05 dBFS）。
## 成品 1.8715s / 48k / 立体声 / 起音 ≈0s / 峰值 @0.877s。不变调、不剪辑主体、不叠加自创音。
##
## **为什么推翻了 15:5x 的 `boot_brand_sting`**：那份是 1.2s、RMS 全程恒定 0.34 的压平版本，
## 「启动出现公众号 logo 时没有 炎途有光.m4a 这个音效」——他要听到的就是那条原音，
## 不是它的压缩变体。`boot_brand_sting` / `boot_sting_crisp` / `boot_sting_heavy` 全部留档不用。
## 复现脚本：tools/_tmp_boot_build.py（build 时从 _before 那份重做，只做上述三步减法）。
##
## ---------------- 以下为历史记录（保留下方时间线依据）----------------
##       （1.9413s / 48k / 立体声 / 峰值 −0.51 dBFS @ 0.9466s / 起音 0.014s）。
##   · 15:03 自合的 `boot_sting_crisp` / `boot_sting_heavy`、以及 15:2x 的瞬态移植 `boot_brand_sting`
##     （从原音 0.19s 切一拍当冲击头）**全部留档不再使用**，文件都还在 assets/audio/ 里；
##     （实测 0–60ms 只有 −51 ~ −37 dB）、加 5ms 淡入防裁切爆音、峰值归一到 −1.5 dBFS。
##     不变调、不剪辑主体、不叠加任何自创音。成品：1.8813s / 峰值 0.8866s / 起音 0.0030s。
## 对位依据（不是估的）：徽章由 scripts/fx/toolbox/logo_intro.gd 的 "splash" 时间表驱动 —
##   `hit = 0.18` 就是徽章弹出那一帧，`studio_out() = title_in − 0.38 − 0.22 = 1.70` 才开始淡出。
##   所以播放点 = 0.18 − 0.003 ≈ **0.18s**，音频的可听起音正压在徽章出现上，
##   峰值自然落在 1.067s（徽章满亮静止段内）。
##   ⚠ 曾有一条指令按「徽章落定 1.60s」推出 0.65s；1.60 在现时间线里并不存在
##     （徽章 0.18 弹出、1.70 起淡出）。照 0.65 播会让前 0.65s 没有声音，
const BOOT_LOGO_FILE := "boot_logo"
const BOOT_LOGO_AT := 0.18
const BOOT_LOGO_DB := -1.0

const FADE_TIME := 1.6
const SFX_POOL := 6

## ---------------- 自适应 BGM（3 层 stems × 3 情绪）----------------
## 结构与素材：D 大调 72 BPM，32 拍 = 26.667s 一个循环；三层同长同速，
## 换情绪时各层按同一 playback position 交叉淡化（0.8–1.2s），所以不会错拍。
## 素材生成：workspace\tools\audio\make_bgm_stems.py（频率量化到整数周期 → 接缝比 1.00x）。
const BGM_DIR := "res://assets/audio/bgm/"
const BGM_LAYERS := ["pad", "lead", "pulse"]
const BGM_MOODS := ["calm", "tense", "warm"]
## 层内目标电平（dB，播放器层）：底垫托住、旋律让位对白、节奏最轻
## 用 var 不用 const：const 字典在 GDScript 里不可写，运行时想微调层音量会被判「给常量赋值」
var BGM_LAYER_DB := {"pad": -9.0, "lead": -13.0, "pulse": -17.0}
const BGM_CROSSFADE := 1.0
## 章节 → 情绪：第一章轻缓、第二章紧迫、第三章温暖落幕
const CHAPTER_BGM_MOOD := {"ch1": "calm", "ch2": "tense", "ch3": "warm"}
const BGM_SILENT_DB := -40.0

## 四条总线：Master 管总音量（设置页），其余三条分门别类
## 五条总线：Master 管总音量（设置页），BGM / SFX / Voice 分门别类，
## Overlay 单独一条只为「对白闪避」——闪避要能单独压叠加层，压不到 SFX 里别的音。
const BUS_NAMES := ["Master", "BGM", "SFX", "Voice", "Overlay"]

var _amb_a: AudioStreamPlayer
var _amb_b: AudioStreamPlayer
var _amb_current: AudioStreamPlayer
var _amb_name := ""
var _music: AudioStreamPlayer
var _music_playing := false
var _music_name := ""
var _opening: AudioStreamPlayer
## 品牌启动音：独占一个播放器，不进 SFX 池——它在冷启动第一秒响，池里那时还没别的音，
## 而且它是一次性的，不需要复用/轮转。
var _boot_logo_player: AudioStreamPlayer
var _boot_logo_timer: Timer
var _boot_logo_armed := false
var _boot_logo_done := false
## 启动音实测起点（AudioServer 自进程启动起的毫秒）：用来证明「比画面先响」不是嘴上说的
var _boot_t0_msec := 0
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_next := 0
var _sfx_cache: Dictionary = {}
var _tweens: Array[Tween] = []
## BGM 三层：每层 A/B 两个播放器才能交叉淡化（同一层换 stream 会断相位）
var _bgm: Dictionary = {}
var _bgm_mood := ""
var _bgm_layer_on: Dictionary = {"pad": true, "lead": true, "pulse": true}
var _voice: AudioStreamPlayer
## 场景叠加层（发酵塔气泡 / 菌灯电流）：独立播放器 + 独立总线，进场换、离场淡出、对白时让位
var _overlay: AudioStreamPlayer
var _overlay_name := ""
## 闪避当前值（dB，0 = 不压，DUCK_DEPTH_DB = 压到底），逐帧逼近目标
var _duck_db := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_boot_t0_msec = Time.get_ticks_msec()
	_ensure_buses()
	_amb_a = _make_player("AmbA", -12.0, "SFX")
	_amb_b = _make_player("AmbB", -12.0, "SFX")
	_amb_current = _amb_a
	_music = _make_player("TitleMusic", -8.0, "BGM")
	_opening = _make_player("Opening", -8.0, "SFX")
	_boot_logo_player = _make_player("BootLogo", BOOT_LOGO_DB, "SFX")
	for i in SFX_POOL:
		_sfx_players.append(_make_player("Sfx%d" % i, -6.0, "SFX"))
	_voice = _make_player("Voice", 0.0, "Voice")
	_overlay = _make_player("Overlay", -24.0, "Overlay")
	_setup_bgm_players()
	apply_volume()
	# 新增控件（剧情选项、玩法按钮都是运行时建的）也要挂上音效
	get_tree().node_added.connect(_on_node_added)
	if SceneRouter.has_signal("scene_changed"):
		SceneRouter.scene_changed.connect(_on_scene_changed)
	_boot_logo_timer = Timer.new()
	_boot_logo_timer.name = "BootLogoTimer"
	_boot_logo_timer.one_shot = true
	# Timer 的 wait_time 必须 > 0，否则引擎报 "Time should be greater than zero"；
	# AT ≤ 0 的路径根本不走 Timer（_tick_boot_logo 里直接同步调），这里给个最小值兜底。
	_boot_logo_timer.wait_time = maxf(BOOT_LOGO_AT, 0.05)
	_boot_logo_timer.timeout.connect(play_boot_logo)
	add_child(_boot_logo_timer)


## 对白闪避：只在叠加层在播时才动 Overlay 总线，平时恒 0（不在总线上留残余偏移）。
func _process(delta: float) -> void:
	_tick_boot_logo()
	if _overlay == null or not _overlay.playing:
		if not is_zero_approx(_duck_db):
			_duck_db = 0.0
			_apply_duck()
		return
	var want := DUCK_DEPTH_DB if (_voice != null and _voice.playing) else 0.0
	if is_equal_approx(_duck_db, want):
		return
	var span := absf(DUCK_DEPTH_DB)
	var rate := span / (DUCK_ATTACK if want < _duck_db else DUCK_RELEASE)  # dB/s
	if want < _duck_db:
		_duck_db = maxf(want, _duck_db - rate * delta)
	else:
		_duck_db = minf(want, _duck_db + rate * delta)
	_apply_duck()


func _apply_duck() -> void:
	var idx := AudioServer.get_bus_index("Overlay")
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, _duck_db)


## 总线只在缺失时补建（默认布局只有 Master），幂等，重复进场景不会堆总线
func _ensure_buses() -> void:
	for bus_name in ["BGM", "SFX", "Voice", "Overlay"]:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
		AudioServer.set_bus_volume_db(idx, 0.0)


func _setup_bgm_players() -> void:
	for layer in BGM_LAYERS:
		_bgm[layer] = {
			"a": _make_player("Bgm_%s_a" % layer, BGM_SILENT_DB, "BGM"),
			"b": _make_player("Bgm_%s_b" % layer, BGM_SILENT_DB, "BGM"),
			"cur": "a",
			"track": "",
		}


func _make_player(player_name: String, volume_db: float, bus: String = "Master") -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.volume_db = volume_db
	player.bus = bus
	add_child(player)
	return player


## 退出时停播、杀 tween 并清缓存：否则导出包退出会报「resources still in use at exit」
func _exit_tree() -> void:
	stop_all()
	_sfx_cache.clear()


## 立即全停（不走淡出、不等 tween）：关服、测试收尾用。
## 播着 ogg 直接 quit 会漏 AudioStreamPlayback / OggPacketSequencePlayback，先静音再退。
func stop_all() -> void:
	_music_playing = false
	_music_name = ""
	_amb_name = ""
	_bgm_mood = ""
	_overlay_name = ""
	for player in [_amb_a, _amb_b, _music, _opening, _voice, _overlay]:
		if player != null and is_instance_valid(player):
			player.stop()
			player.stream = null
	for layer in _bgm.keys():
		for slot in ["a", "b"]:
			var bgm_player: AudioStreamPlayer = _bgm[layer][slot]
			if bgm_player != null and is_instance_valid(bgm_player):
				bgm_player.stop()
				bgm_player.stream = null
		_bgm[layer]["track"] = ""
	for player in _sfx_players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	for tw in _tweens:
		if is_instance_valid(tw):
			tw.kill()
	_tweens.clear()
	# 闪避归零：否则全停之后 Overlay 总线还压着 3dB，下次进场第一声是闷的
	_duck_db = 0.0
	_apply_duck()


## 所有 tween 走这里建，退出时统一收；顺手剪掉已结束的引用
func _new_tween() -> Tween:
	var tw := create_tween()
	_tweens = _tweens.filter(func(t): return is_instance_valid(t) and t.is_valid())
	_tweens.append(tw)
	return tw


# ---------------- 音量 ----------------

## 设置页改完音量后调用：Master 总线按 0-1 线性值换算 dB
func apply_volume() -> void:
	var volume := float(GameState.ui_settings.get("master_volume", 0.8))
	var master := AudioServer.get_bus_index("Master")
	if volume <= 0.001:
		AudioServer.set_bus_mute(master, true)
		return
	AudioServer.set_bus_mute(master, false)
	AudioServer.set_bus_volume_db(master, linear_to_db(clampf(volume, 0.0, 1.0)))


# ---------------- 环境音 ----------------

## 按天象切环境音；同一首不重播。
## 真的换了环境音轨时补一记转场音（WEATHER_SFX），和 1.6s 交叉淡入同拍起。
## 进场后第一次 set_weather 不算「切换」——那是场景默认环境音在落位，不该响。
func set_weather(mode: String) -> void:
	var track := str(WEATHER_AMBIENCE.get(mode, "amb_calm"))
	var changed := _amb_name != "" and track != _amb_name
	play_ambience(track)
	if changed and WEATHER_SFX.has(track):
		play_sfx(str(WEATHER_SFX[track]))


func play_ambience(track_name: String) -> void:
	if track_name == "" or track_name == _amb_name:
		return
	var stream := _load_stream(track_name)
	if stream == null:
		return
	_amb_name = track_name
	var incoming := _amb_b if _amb_current == _amb_a else _amb_a
	var outgoing := _amb_current
	var target_db: float = float(AMBIENCE_LEVEL.get(track_name, -12.0))
	incoming.stream = stream
	incoming.volume_db = -40.0
	incoming.play()
	var tw := _new_tween()
	tw.set_parallel(true)
	tw.tween_property(incoming, "volume_db", target_db, FADE_TIME)
	tw.tween_property(outgoing, "volume_db", -40.0, FADE_TIME)
	tw.chain().tween_callback(func():
		if outgoing != _amb_current:
			outgoing.stop())
	_amb_current = incoming
	_tweens.append(tw)


# ---------------- 场景音乐 ----------------

## 播一首场景音乐；同名不重播（跨场景连续，例如章末卡 → 滚屏 → 结局都是 music_outro）
func play_music(track_name: String) -> void:
	if track_name == "" or track_name == _music_name:
		return
	var stream := _load_stream(track_name)
	if stream == null:
		return
	_music_name = track_name
	_music.stream = stream
	_music.volume_db = -40.0
	_music.play()
	_music_playing = true
	var target_db: float = float(MUSIC_LEVEL.get(track_name, -8.0))
	var tw := _new_tween()
	tw.tween_property(_music, "volume_db", target_db, 2.0)


func stop_music(fade: float = 1.0) -> void:
	if not _music_playing:
		return
	_music_playing = false
	_music_name = ""
	var tw := _new_tween()
	tw.tween_property(_music, "volume_db", -40.0, fade)
	tw.tween_callback(func(): _music.stop())


## 兼容旧接口（Title.tscn / 旧测试都调这两个）
func play_title_music() -> void:
	play_music("music_title")


func stop_title_music() -> void:
	stop_music()


# ---------------- 开场动画 ----------------

## 开场动画音频接口：事件名由 scripts/ui/opening.gd 报到：start（淡入起）/ card_in（字幕卡入）/ end（进标题）。
func play_opening_cue(cue: String) -> void:
	var track_name := str(OPENING_CUES.get(cue, ""))
	if track_name == "":
		return
	var stream := _load_stream(track_name)
	if stream == null:
		return
	_opening.stop()
	_opening.stream = stream
	_opening.play()


# ---------------- 品牌启动音（炎途有光 logo）----------------

## 冷启动时 Splash 就是 run/main_scene，SceneRouter 不为它发 scene_changed，
## 所以在 _process 里等它成为当前场景，再让 Timer 节点起跑。
## 刻意**不用 create_timer 协程**：协程在测试提前退出时会留下悬挂的 SceneTreeTimer，
## 实测 `--quit-after` 早退报「2 ObjectDB instances were leaked」，那正是门禁 $LEAK_PATTERN 会判红的东西。
## Timer 是子节点，随树一起释放，不会漏。
func _tick_boot_logo() -> void:
	if _boot_logo_armed:
		return
	var cur: Node = get_tree().current_scene
	if cur == null or str(cur.name) != "Splash":
		return
	_boot_logo_armed = true
	# AT ≤ 0 = 立刻响：不排 Timer。wait_time = 0 的 Timer 要等下一帧才 timeout，
	# 而这条音的意义在于「画面还没出来它已经响」，所以直接同步调。
	if BOOT_LOGO_AT <= 0.0:
		play_boot_logo()
		return
	# 关键：Timer 是从**这一帧**开始计时的，不是从 AudioManager 就绪开始。
	# 首帧可能已经用掉几十到上百毫秒（headless 实测首帧落在 0.09s 左右），
	# 直接 start() 会把落点整体推后，实测 0.27s vs 排期 0.18s 差 91ms——对位就废了。
	# 所以按「剩余时间」起计时，让真实落点回到 BOOT_LOGO_AT 上。
	var remain: float = BOOT_LOGO_AT - _boot_elapsed()
	if remain <= 0.0:
		play_boot_logo()
		return
	if _boot_logo_timer != null:
		_boot_logo_timer.wait_time = remain
		_boot_logo_timer.start()


## 从 AudioManager 就绪到此刻的秒数（启动音实测落点用）。
## 进程启动锚点（毫秒，Time.get_ticks_msec 口径，取自本 autoload 首次 _ready）。
## 动效师量 BOOT_MS 请读这个，别读 title.gd 的「标题场景创建」——那个量与进程启动无关，
## 12:0x 那轮打出来的 0 就是它（标题场景自己 _ready 时取锚点，等于自己减自己）。
## 用法：`var boot_ms := Time.get_ticks_msec() - AudioManager.boot_epoch_msec()`
func boot_epoch_msec() -> int:
	return _boot_t0_msec


func _boot_elapsed() -> float:
	if _boot_t0_msec <= 0:
		return 0.0
	return float(Time.get_ticks_msec() - _boot_t0_msec) / 1000.0


## 播品牌启动音。默认由 _tick_boot_logo 排的 Timer 触发；
## 动效师若想在 splash_ink_v7._pose 里用 E_IN 精确对位，也可以直接调它——重复调用只认第一次。
func play_boot_logo() -> void:
	if _boot_logo_done or _boot_logo_player == null:
		return
	var stream := _load_stream(BOOT_LOGO_FILE)
	if stream == null:
		return
	_boot_logo_done = true
	_boot_logo_player.stop()
	_boot_logo_player.stream = stream
	_boot_logo_player.play()
	# 打实测时间，不是打常量：BOOT_LOGO_AT 只是排期意图，真实落点要能被日志证明。
	print("BOOT_LOGO_PLAYED t=%.2f (排期 %.2f / 实测 +%.0fms)"
			% [_boot_elapsed(), BOOT_LOGO_AT, _boot_elapsed() * 1000.0])


# ---------------- 自适应 BGM（3 层 stems）----------------

## 换情绪：三层各自交叉淡化到新变体，同一起播位置 → 层间永远不错拍。
func set_bgm_mood(mood: String) -> void:
	if mood == "" or mood == _bgm_mood or not BGM_MOODS.has(mood):
		return
	_bgm_mood = mood
	for layer in BGM_LAYERS:
		_start_layer_stream(layer, "stem_%s_%s" % [layer, mood])
	# 机器忙时三层的 play() 可能被拖到不同帧（实测漂 93ms，pulse 与 lead 形成 flam）。
	# 起播后一帧再校一次相位，把硬件/调度抖动抹平；正常机器上这里是空操作。
	resync_bgm.call_deferred()


## 章节驱动情绪：第一章轻缓、第二章紧迫、第三章温暖落幕
func set_bgm_chapter(chapter: String) -> void:
	set_bgm_mood(str(CHAPTER_BGM_MOOD.get(chapter, "calm")))


## 单独开关某一层（pad 无条件开；lead/pulse 可按剧情摘掉）
func set_bgm_layer(layer: String, enabled: bool) -> void:
	if not _bgm.has(layer):
		return
	_bgm_layer_on[layer] = enabled
	var target := _layer_target(layer)
	var entry: Dictionary = _bgm[layer]
	var tw := _new_tween()
	tw.set_parallel(true)
	for slot in ["a", "b"]:
		var p: AudioStreamPlayer = entry[slot]
		tw.tween_property(p, "volume_db", target, BGM_CROSSFADE)


func set_bgm_layer_volume_db(layer: String, db: float) -> void:
	if BGM_LAYER_DB.has(layer):
		BGM_LAYER_DB[layer] = db


func stop_bgm(fade: float = BGM_CROSSFADE) -> void:
	_bgm_mood = ""
	var tw := _new_tween()
	tw.set_parallel(true)
	for layer in _bgm.keys():
		for slot in ["a", "b"]:
			var p: AudioStreamPlayer = _bgm[layer][slot]
			tw.tween_property(p, "volume_db", BGM_SILENT_DB, fade)


func bgm_layer_playing(layer: String) -> bool:
	if not _bgm.has(layer):
		return false
	var entry: Dictionary = _bgm[layer]
	return (entry[entry["cur"]] as AudioStreamPlayer).playing


## 相位基准：pad 层（无条件始终在播）的播放位置
func _bgm_ref_pos() -> float:
	if not _bgm.has("pad"):
		return 0.0
	var pad: AudioStreamPlayer = _bgm["pad"][_bgm["pad"]["cur"]]
	return pad.get_playback_position() if pad.playing else 0.0


## 把三层播放位置校回基准（漂移 >30ms 才 seek，正常机器上不做事）
func resync_bgm() -> void:
	var ref := _bgm_ref_pos()
	for layer in _bgm.keys():
		var p: AudioStreamPlayer = _bgm[layer][_bgm[layer]["cur"]]
		if p != null and p.playing and absf(p.get_playback_position() - ref) > 0.03:
			p.seek(ref)


func _layer_target(layer: String) -> float:
	return float(BGM_LAYER_DB.get(layer, -12.0)) if bool(_bgm_layer_on.get(layer, true)) else BGM_SILENT_DB


func _start_layer_stream(layer: String, track: String) -> void:
	if not _bgm.has(layer):
		return
	var stream := _load_stream_from(BGM_DIR, track)
	if stream == null:
		return
	var entry: Dictionary = _bgm[layer]
	var cur: AudioStreamPlayer = entry[entry["cur"]]
	var next_slot := "b" if str(entry["cur"]) == "a" else "a"
	var nxt: AudioStreamPlayer = entry[next_slot]
	# 从同一位置接上：三层长度一致，播放位置对齐后交叉淡化不会有相位台阶。
	# 基准必须取「pad」（始终在播的那层），不能各层取自己——各取自己会把各层原有的
	# 漂移原样带进新变体，越换越散（实测过一次 93ms 的 flam）。
	var pos := cur.get_playback_position() if cur.playing else 0.0
	if layer != "pad":
		pos = _bgm_ref_pos()
	nxt.stream = stream
	nxt.volume_db = BGM_SILENT_DB
	nxt.play(pos)
	entry["cur"] = next_slot
	entry["track"] = track
	var target := _layer_target(layer)
	var tw := _new_tween()
	tw.set_parallel(true)
	tw.tween_property(nxt, "volume_db", target, BGM_CROSSFADE)
	tw.tween_property(cur, "volume_db", BGM_SILENT_DB, BGM_CROSSFADE)
	tw.chain().tween_callback(func():
		var still: String = _bgm[layer]["cur"]
		if _bgm[layer][still] != cur:
			cur.stop())


# ---------------- 场景叠加层（在场感，不抢对白）----------------

## 进场景时挂一层该地点特有的持续声；传空串 = 淡出摘层。
func play_overlay(track_name: String) -> void:
	if _overlay == null:
		return
	if track_name == "":
		stop_overlay()
		return
	if track_name == _overlay_name and _overlay.playing:
		return
	var stream := _load_stream(track_name)
	if stream == null:
		return
	var target := float(OVERLAY_LEVEL.get(track_name, -24.0))
	_overlay.stream = stream
	_overlay.volume_db = -40.0
	_overlay.play()
	_overlay_name = track_name
	_new_tween().tween_property(_overlay, "volume_db", target, OVERLAY_FADE)


func stop_overlay(fade: float = OVERLAY_FADE) -> void:
	if _overlay == null or not _overlay.playing:
		_overlay_name = ""
		return
	_overlay_name = ""
	_new_tween().tween_property(_overlay, "volume_db", -40.0, fade)
	_new_tween().tween_callback(func():
		if _overlay != null and is_instance_valid(_overlay) and _overlay_name == "":
			_overlay.stop())


# ---------------- 配音（Voice 总线）----------------

## 配音文件命名 = 章节节点 id（c1_0102 / c1_0400 …）。
## 这样不需要维护「节点 → 文件」映射表，调用侧一句 play_voice_node(node_id) 就够；
## 没配音的节点静默返回，不影响流程推进。
const VOICE_DIR := "res://assets/audio/voice/"


## 按章节节点 id 播该句配音（story 里读到 node_id 时调用）。返回是否真有音源。
## 没有配音的节点（旁白 / 未配）＝此刻不该有任何配音在响：把上一句收掉。
## 否则玩家连点推进时，会出现「旁白底下还压着上一句台词」的叠音。
func play_voice_node(node_id: String) -> bool:
	if node_id == "" or not has_voice(node_id):
		stop_voice()
		return false
	return play_voice(node_id)


func has_voice(node_id: String) -> bool:
	for ext in [".ogg", ".wav", ".mp3"]:
		if ResourceLoader.exists(VOICE_DIR + node_id + ext):
			return true
	return false


## 配音片段：assets/audio/voice/<clip>.ogg|wav|mp3。没接线时静默返回，不影响流程。
func play_voice(clip: String) -> bool:
	var stream := _load_stream_from(VOICE_DIR, clip)
	if stream == null or _voice == null:
		return false
	_voice.stop()
	_voice.stream = stream
	_voice.play()
	return true


func stop_voice() -> void:
	if _voice != null:
		_voice.stop()


# ---------------- 音效 ----------------

func play_sfx(kind: String) -> void:
	if not SFX_FILES.has(kind):
		return
	var stream := _load_stream(str(SFX_FILES[kind]))
	if stream == null or _sfx_players.is_empty():
		return
	var player := _sfx_players[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	player.volume_db = float(SFX_LEVEL.get(kind, SFX_DEFAULT_DB))
	player.stream = stream
	player.play()


# ---------------- 玩法层接线（16:4x）：调用方只写一行，映射与节流都收在这里 ----------------

## 三桥在 bridge_balance_model.gd 里的模型键是 barrier / immune / **brain**（脑轴），
## 而音效键是 bridge_barrier / bridge_immune / bridge_axis —— 名字对不上。
## 映射写在这里，调用方只给模型键：每处各写一遍 if/else 的话，漏一个就哑一座桥。
const BRIDGE_SFX := {
	"barrier": "bridge_barrier",
	"immune": "bridge_immune",
	"brain": "bridge_axis",
	"axis": "bridge_axis",  # 别处若用 axis 叫脑轴，同样认得，不至于静音
}


## 三桥拉杆拨了一下：先给「我动了」，再给「它变成了什么」。
## 两层分开是刻意的——只有一层时，玩家分不清是自己扳了杆还是数值自己跳了。
func play_bridge_delta(lever_key: String) -> void:
	play_sfx("bridge_lever")
	var tone := str(BRIDGE_SFX.get(lever_key, ""))
	if tone != "":
		play_sfx(tone)


## 菌群涨跌：delta 用 game_state.colony_apply_meal() 里 diversity 的**变化量**（改前 − 改后）。
## 0 不响——没变化还给反馈，玩家会以为出事了。
func play_colony_delta(delta: int) -> void:
	if delta > 0:
		play_sfx("colony_up")
	elif delta < 0:
		play_sfx("colony_down")


var _type_ticks_left := 2


## 打字机逐字：**每 2–3 字一次**，不是每字一次（每字一次会连成马达声）。
## 间隔 2/3 由字符索引确定性打散，不做固定交替——定死 2,3,2,3 会被听成节拍器，比不响更吵。
## 返回本次是否真的响了，供门禁数「20 字里响了几次」。
func play_type_tick_at(char_index: int) -> bool:
	_type_ticks_left -= 1
	if _type_ticks_left > 0:
		return false
	play_sfx("type_tick")
	var jitter := int(absf(sin(float(char_index) * 12.9898) * 43758.5453)) % 2
	_type_ticks_left = 2 + jitter
	return true


## 换行/换屏时调一次：新一句的第一个字不响（否则每句开头都「嗒」一下）
func reset_type_tick() -> void:
	_type_ticks_left = 2


## 城门木牌菜单按钮（scripts/ui/menu_button.gd，class_name TitleMenuButton）：
## 正式标题页走 MenuV3，这一族按钮按下去要有木质叩击，而不是通用 click。
## 用脚本路径判断而不是 `is TitleMenuButton`：autoload 不该依赖别人的 class_name 注册顺序。
const PLAQUE_BUTTON_SCRIPT := "menu_button.gd"


func _is_plaque_button(button: Button) -> bool:
	var scr: Script = button.get_script()  # 返回值是 Variant，显式标类型（本项目警告当错误）
	if scr == null:
		return false
	return str(scr.resource_path).get_file() == PLAQUE_BUTTON_SCRIPT


## 把 Button 统一挂上 click / hover（重复调用安全）
func wire_button(button: Button) -> void:
	if button.has_meta("audio_wired"):
		return
	button.set_meta("audio_wired", true)
	var press_kind := "plaque" if _is_plaque_button(button) else "click"
	button.pressed.connect(func(): play_sfx(press_kind))
	button.set_meta("audio_press_kind", press_kind)
	button.mouse_entered.connect(func(): play_sfx("hover"))
	# 禁用态点按给个闷「嗒」反馈：比 error 轻，不抢错误提示的戏
	button.gui_input.connect(_on_button_gui_input.bind(button))


func _on_button_gui_input(event: InputEvent, button: Button) -> void:
	var mb := event as InputEventMouseButton
	if button.disabled and mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		play_sfx("disabled")


func _on_node_added(node: Node) -> void:
	if node is Button:
		var btn := node as Button
		# 剧情选项走自己那一族音（出现/悬停/选中三段式），不能用通用 hover/click 顶替：
		# 选项卡是「做决定」的地方，声音要比普通按钮更郑重、更重。
		if _is_choice_button(btn):
			_wire_choice_button(btn)
		else:
			wire_button(btn)
	# 木牌菜单不是 Button：美术侧 MenuPlaques 组件用 TextureRect + gui_input 做牌面，
	# 新增节点时同样接上（重建菜单也能接住）。判据见 _is_plaque_face()。
	elif node is TextureRect:
		var tr := node as TextureRect
		if _is_plaque_face(tr):
			_wire_plaque_face(tr)
	elif node is HSlider:
		_wire_slider(node as HSlider)


## 剧情选项卡的判据：挂在名为 Choices 的容器下（scripts/story/story.gd:17 的 choices_box）。
## 用容器名而不是「按钮文字像选项」——文字会改，容器名是结构。
const CHOICES_BOX_NAME := "Choices"


func _is_choice_button(button: Button) -> bool:
	var n: Node = button.get_parent()
	while n != null:
		if n.name == CHOICES_BOX_NAME:
			return true
		n = n.get_parent()
	return false


## 选项卡：出现 → option_in（只管第一枚入树的那一下）、悬停 → option_hover、按下 → option_pick
func _wire_choice_button(button: Button) -> void:
	if button.has_meta("audio_wired"):
		return
	button.set_meta("audio_wired", true)
	button.set_meta("audio_press_kind", "option_pick")
	button.mouse_entered.connect(func(): play_sfx("option_hover"))
	button.pressed.connect(func(): play_sfx("option_pick"))
	# 第一枚按钮入树 = 这一组选项刚刚出现（story._show_choices 先清空再逐枚 add_child）
	if button.get_index() == 0:
		play_sfx("option_in")


## 设置页滑块：只在「开始拖动」时给一声，不在 value_changed 上挂——
## 拖动过程每帧都变，挂上去就是一串机关枪。
func _wire_slider(slider: HSlider) -> void:
	if slider.has_meta("audio_wired"):
		return
	slider.set_meta("audio_wired", true)
	slider.drag_started.connect(func(): play_sfx("click"))


## 木牌牌面判据：可点（MOUSE_FILTER_STOP）+ 手型光标 + 挂在 MenuPlaques 子树里。
## 三条同时成立才算，避免把装饰用的 TextureRect 也接出声音。
func _is_plaque_face(tr: TextureRect) -> bool:
	if tr.mouse_filter != Control.MOUSE_FILTER_STOP:
		return false
	if tr.mouse_default_cursor_shape != Control.CURSOR_POINTING_HAND:
		return false
	var n: Node = tr.get_parent()
	while n != null:
		if n.name == "MenuPlaques":
			return true
		n = n.get_parent()
	return false


func _wire_plaque_face(tr: TextureRect) -> void:
	if tr.has_meta("audio_wired"):
		return
	tr.set_meta("audio_wired", true)
	tr.mouse_entered.connect(func(): play_sfx("hover"))
	tr.gui_input.connect(func(event: InputEvent):
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			play_sfx("plaque"))


## 进场后扫一遍已存在的木牌（组件是脚本建的，node_added 可能早于牌面成型）
func _wire_existing_plaques() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var mp := scene.find_child("MenuPlaques", true, false)
	if mp != null:
		_wire_plaque_subtree(mp)


func _wire_plaque_subtree(n: Node) -> void:
	for c in n.get_children():
		if c is TextureRect and _is_plaque_face(c as TextureRect):
			_wire_plaque_face(c as TextureRect)
		_wire_plaque_subtree(c)


# ---------------- 内部 ----------------

func _on_scene_changed(path: String) -> void:
	var music := str(SCENE_MUSIC.get(path, ""))
	if music != "":
		play_music(music)
	else:
		stop_music()
	if SCENE_AMBIENCE.has(path):
		play_ambience(str(SCENE_AMBIENCE[path]))
	# 叠加层：有就挂、没有就摘（跨场景不许留上一条的余音）
	play_overlay(str(SCENE_OVERLAY.get(path, "")))
	# 场景入场音：切场那一记「落地」（SCENE_ENTRY_SFX 没登记的场景保持安静）
	if SCENE_ENTRY_SFX.has(path):
		play_sfx(str(SCENE_ENTRY_SFX[path]))
	elif DOORWIND_SCENES.has(path):
		play_sfx("doorwind")  # 没专项入场音的游戏场景：一层风穿门缝，别让切场是硬切
	# 菜单组件是脚本建的，等它建完再扫牌面（deferred 一帧）
	_wire_existing_plaques.call_deferred()


func _load_stream(track_name: String) -> AudioStream:
	return _load_stream_from(AUDIO_DIR, track_name)


func _load_stream_from(dir: String, track_name: String) -> AudioStream:
	var cache_key := dir + track_name
	if _sfx_cache.has(cache_key):
		return _sfx_cache[cache_key]
	# 顺序 = 体积/质量优先：ogg（循环轨已转 ogg，省 ~9/10 体积）→ wav（短音效）
	# → mp3（MiniMax TTS 的原始输出，配音目录直接吃，不必先转码）
	var path := ""
	for ext in [".ogg", ".wav", ".mp3"]:
		if ResourceLoader.exists(dir + track_name + ext):
			path = dir + track_name + ext
			break
	if path == "":
		push_warning("[音频] 找不到音源：%s（ogg/wav/mp3 均无）" % (dir + track_name))
		return null
	var stream: AudioStream = load(path)
	if stream == null:
		return null
	# 循环配置：ogg 在 .ogg.import 的 loop=true；wav 在 .wav.import 的 edit/loop_mode=2（Forward）。
	# 运行时不要再改 loop_end——设成 0 会变成零长度循环，音频线程会被拖成忙等。
	_sfx_cache[cache_key] = stream
	return stream
