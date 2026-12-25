class_name Audio
extends Node
## 音效和音乐的播放（docs/design/ui.md 第 7 节）。对外只有静态方法，页面只调它们，不直接碰 AudioStreamPlayer：
## - play 现在就放一个音效；cue 让音效最响的一下落在 until 秒（真实时间）之后；cancel 去掉还没开始放的；
## - music 换音乐（平时 calm、战斗 battle），stop_music 停掉；apply_settings 按 GameSettings 设两条总线（Music、SFX）的音量和静音；
## - quiet 标一个按下去自己有声音的按钮（刷新、升级、买），不放点击。
## 第一次用到时在场景树的根下面建一个节点（播放器、排着的音效都在它上面），并监听新加进来的按钮：凡是 BaseButton 按下都放点击。
## 同一个音效 THROTTLE 毫秒（真实时间）里只放一次。没有声音设备时（无头运行、截图）照常记下放过什么（recent、current），不建播放器。
## 什么事放什么在 SoundRules。素材由仓库外的设计工作区生成，出处见 assets/audio/CREDITS.md。

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC := {"calm": "res://assets/audio/music/calm_loop.ogg", "battle": "res://assets/audio/music/battle_loop.ogg"}
## 用别的文件的音效（用户试听后换的：支援、振奋、唤醒轮了一圈）；不在这里的，文件和音效同名
const FILES := {"support": "awaken", "inspire": "support", "awaken": "inspire"}
## 试听后调的：增减多少 dB，加在每次播放给的上面
const GAINS := {"click": -10.0, "coin_sell": -5.0}
## 落点：每个音效从开头到最响的一下多少毫秒（按它用的文件；包络到峰值七成的时间，5 毫秒的窗）。换了素材要重量。
## 胜利、失败从头就响，不对点
const PEAKS := {
	"click": 24, "pickup": 17, "drop": 11, "coin_buy": 17, "coin_sell": 17, "reject": 4, "panel_open": 52, "panel_close": 70,
	"refresh": 193, "upgrade": 202, "merge": 283,
	"clash": 33, "assist": 108, "backlash": 40, "sturdy": 19, "shelter_break": 23, "lethal": 20, "death": 35, "extra_damage": 31,
	"rage": 89, "rally": 19, "support": 124, "inspire": 66, "corrode": 67,
	"awaken": 12, "wealth": 14, "bless": 188, "grant": 89, "copy": 20, "clear": 49, "raise": 92,
	"victory": 0, "defeat": 0,
}
const THROTTLE := 100
## 最多同时放几个音效，再多的不放
const VOICES := 24
## 两首音乐交叉淡入淡出多久；从没有音乐起（启动、停掉之后）淡入多久
const FADE := 0.5
const FIRST_FADE := 1.0
## 停掉音乐时淡出多久（先快后慢，不突然断）
const STOP_FADE := 0.4
const QUIET := &"own_sound"
## recent 最多记几个
const KEEP := 64

## 最近放过的音效（被节流的不算），测试核对用
static var recent: Array[String] = []
## 现在的音乐，还没放过是 ""
static var current := ""
static var _node: Audio
static var _last := {}  # 音效 -> 上一次放是什么时候（毫秒）
static var _next_token := 0

var _streams := {}
var _voices: AudioStreamPlaybackPolyphonic
var _players := {}  # 音乐 -> 播放器
var _fade: Tween
## 排着的音效：{token, id, left（还有几秒开始放）, pitch, gain}
var _queue: Array[Dictionary] = []


# ---------- 对外 ----------

## 现在就放：pitch 是升降几个半音，gain 是增减多少 dB
static func play(id: String, pitch := 0, gain := 0.0) -> void:
	var node := _instance()
	if not _allow(id, Time.get_ticks_msec()):
		return
	recent.append(id)
	if recent.size() > KEEP:
		recent.pop_front()
	if node._voices:
		node._voices.play_stream(node._streams[id], 0.0, gain + GAINS.get(id, 0.0), _scale(pitch))


## until 秒（真实时间）之后是画面上的那一下：提前开始放，让最响的一下落在那一刻；来不及提前就现在放。
## 返回排着的编号（给 cancel），已经放了是 0
static func cue(id: String, until: float, pitch := 0, gain := 0.0) -> int:
	var wait := wait_for(id, until, pitch)
	if wait <= 0:
		play(id, pitch, gain)
		return 0
	_next_token += 1
	_instance()._queue.append({"token": _next_token, "id": id, "left": wait, "pitch": pitch, "gain": gain})
	return _next_token


## 去掉还没开始放的（跳过战斗、跳过开卡包的动画）；正在响的不掐
static func cancel(tokens: Array[int]) -> void:
	if not is_instance_valid(_node):
		return
	_node._queue = _node._queue.filter(func(item): return item.token not in tokens)


## 过几秒开始放，最响的一下才落在 until 秒之后；来不及是 0
static func wait_for(id: String, until: float, pitch := 0) -> float:
	return maxf(0.0, until - lead(id, pitch))


## 从开始放到最响的一下多少秒（升调放得快，跟着变短）
static func lead(id: String, pitch := 0) -> float:
	return PEAKS[id] / 1000.0 / _scale(pitch)


## 音效用的文件
static func path(id: String) -> String:
	return SFX_DIR + FILES.get(id, id) + ".wav"


## 换音乐，交叉淡入淡出；和正在放的一样就什么都不做。两首各自记着放到哪，换回来接着放
static func music(which: String) -> void:
	if which == current:
		return
	var first := current == ""
	current = which
	var node := _instance()
	if node.is_inside_tree():
		node._crossfade(FIRST_FADE if first else FADE)


## 停掉音乐（很快地淡出，记着放到哪）。返回要等几秒才静下来：本来就听不到音乐时（没有声音设备、关了音乐）是 0
static func stop_music() -> float:
	if current == "":
		return 0.0
	current = ""
	var node := _instance()
	if node._players.is_empty():
		return 0.0
	node._crossfade(STOP_FADE, Tween.EASE_OUT)
	return 0.0 if AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) else STOP_FADE


## 按 GameSettings 设两条总线的音量和静音
static func apply_settings() -> void:
	_instance()
	_set_bus("Music", GameSettings.volumes.music, GameSettings.sound_on.music)
	_set_bus("SFX", GameSettings.volumes.sfx, GameSettings.sound_on.sfx)


## 滑块（0–100）到音量（线性）：按平方走，50 约是 −12 dB，100 是素材原来的响度
static func volume(value: float) -> float:
	return pow(clampf(value, 0, 100) / 100.0, 2)


## 按下去自己有声音的按钮，不放点击
static func quiet(button: BaseButton) -> void:
	button.set_meta(QUIET, true)
	if is_instance_valid(_node) and button.pressed.is_connected(_node._on_button_pressed):
		button.pressed.disconnect(_node._on_button_pressed)


# ---------- 里面 ----------

static func _instance() -> Audio:
	if not is_instance_valid(_node):
		_node = Audio.new()
		_node.name = "Audio"
		_node.process_mode = PROCESS_MODE_ALWAYS
		for bus in ["Music", "SFX"]:
			if AudioServer.get_bus_index(bus) < 0:
				AudioServer.add_bus()
				AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		var tree: SceneTree = Engine.get_main_loop()
		tree.node_added.connect(_node._on_node_added)
		# 第一次用到常常在场景的 _ready 里，这时根节点还不能加子节点
		tree.root.add_child.call_deferred(_node)
	return _node


## 节流：now（毫秒）这一刻能不能放 id，能放就记下
static func _allow(id: String, now: int) -> bool:
	if now - _last.get(id, -THROTTLE) < THROTTLE:
		return false
	_last[id] = now
	return true


## 升降几个半音对应的播放速度
static func _scale(pitch: int) -> float:
	return pow(2.0, pitch / 12.0)


static func _set_bus(bus: String, value: float, on: bool) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_linear(index, volume(value))
	AudioServer.set_bus_mute(index, not on or value <= 0)


func _ready() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		return
	for id in PEAKS:
		_streams[id] = load(path(id))
	var sfx := AudioStreamPlayer.new()
	sfx.stream = AudioStreamPolyphonic.new()
	sfx.stream.polyphony = VOICES
	sfx.bus = &"SFX"
	add_child(sfx)
	sfx.play()
	_voices = sfx.get_stream_playback()
	for id in MUSIC:
		var player := AudioStreamPlayer.new()
		player.stream = load(MUSIC[id])
		player.bus = &"Music"
		player.volume_linear = 0
		add_child(player)
		_players[id] = player
	if current:
		_crossfade(FIRST_FADE)


## 退出游戏时停掉，免得正在放的留到引擎收尾报泄漏
func _exit_tree() -> void:
	_voices = null
	for player in get_children():
		player.stop()


## 排着的音效到时间就放
func _process(delta: float) -> void:
	var due: Array[Dictionary] = []
	for item in _queue:
		item.left -= delta
		if item.left <= 0:
			due.append(item)
	if due.is_empty():
		return
	_queue = _queue.filter(func(item): return item.left > 0)
	for item in due:
		play(item.id, item.pitch, item.gain)


## 现在的那首淡入（没放过从头放，停着的接着放），别的淡出后停住；等功率（正弦、余弦），中间不凹下去。
## 没有接着的一首时（stop_music）淡出用 EASE_OUT：先快后慢
func _crossfade(seconds: float, out := Tween.EASE_IN) -> void:
	if _players.is_empty():
		return
	if _fade:
		_fade.kill()
	_fade = create_tween().set_parallel()
	for id in _players:
		var player: AudioStreamPlayer = _players[id]
		if id == current:
			player.stream_paused = false
			if not player.playing:
				player.play()
			_fade.tween_property(player, "volume_linear", 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		elif player.playing:
			_fade.tween_property(player, "volume_linear", 0.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(out)
			_fade.tween_callback(func(): player.stream_paused = true).set_delay(seconds)


func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.has_meta(QUIET) and not node.pressed.is_connected(_on_button_pressed):
		node.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play("click")
