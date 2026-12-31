class_name PackFx
extends Control
## 打开卡包的动画（docs/design/ui.md 6.9，样稿 mockups/adventure/pack_open.png），约 1.25 秒，点一下随时跳到最后：
## 1. 落下（FALL）：画面压暗，卡包从手牌那里落到画面中间，后面一圈光芒；商店（页面给的 fade_out）跟着暗层一起淡出；
## 2. 一晃（SHAKE）：卡包左右晃一下（缓入缓出，越晃越小），圆章发光，光芒变强；
## 3. 飞出（FLY）：一闪，几张牌飞向商店的位置（边飞边转正、变大），卡包化成光；
## 4. 收尾（END）：暗层、光芒淡出。
## 飞的就是 BuildBoard 上待选的那几张卡牌节点（动画时提到暗层上面），落定的位置、大小就是它们平时的样子，换回来没有跳变；
## 播完把它们放回原来的图层。逻辑在动画前已经生效（和合成的动画同一个做法）：这里只画，播完调 done。
## 盖住整个页面，挡住点击（点一下跳过）。

const Z := 1300
const FALL := 0.35
const SHAKE := 0.3
const FLY := 0.4
const END := 0.2
## 卡包的大小（PC、手机）
const PACK := {false: 380.0, true: 440.0}
const DIM := Color(0.012, 0.02, 0.055, 0.72)
## 飞出去之前牌的大小（相对平时）和歪的角度
const CARD_START := 0.4
const TILTS := [-16.0, 5.0, 17.0, -8.0]
## 一晃的最大角度
const WOBBLE := 9.0

var done := Callable()
var _dim := ColorRect.new()
var _rays := Control.new()
var _pack := TextureRect.new()
## 飞的牌（卡牌节点）和它们落下的中心
var _cards: Array = []
var _targets: Array = []
var _fade_out: Array = []
var _fade_in: Array = []
var _tween: Tween
## 光芒：亮度（0–1）、转的角度；闪光：亮度
var _glow := 0.0
var _turn := 0.0
var _flash := 0.0
var _landed := false
## 排着的声音：卡包落到中间、牌飞出的那一闪；跳过时没放的不再放
var _cues: Array[int] = []


## 在 page 上播：pack 是卡包的 id，from 是手牌里那张卡包在画布上的范围，cards 是摆出来的牌（BuildBoard 上的卡牌节点，
## 平时的样子已经摆好），targets 是它们落下的中心（就是平时的位置）；fade_out 是跟着暗层淡出的东西（商店的牌、底板），
## fade_in 是同时淡入的（待选的那一块）；播完（或点一下跳过）调 on_done
static func play(page: Control, pack: String, from: Rect2, cards: Array, targets: Array, on_done: Callable, fade_out: Array = [],
		fade_in: Array = []) -> PackFx:
	var fx := PackFx.new()
	fx.done = on_done
	page.add_child(fx)
	fx._start(pack, from, cards, targets, fade_out, fade_in)
	return fx


## 整个动画多长（落下、一晃、飞出、收尾）
static func length() -> float:
	return FALL + SHAKE + FLY + END


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_as_relative = false
	z_index = Z


func _start(pack: String, from: Rect2, cards: Array, targets: Array, fade_out: Array, fade_in: Array) -> void:
	_cards = cards
	_targets = targets
	_fade_out = fade_out
	_fade_in = fade_in
	for item in _fade_in:
		item.modulate.a = 0.0
	_dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_dim.mouse_filter = MOUSE_FILTER_IGNORE
	_dim.color = DIM
	_dim.modulate.a = 0.0
	add_child(_dim)
	_rays.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_rays.mouse_filter = MOUSE_FILTER_IGNORE
	_rays.draw.connect(_draw_rays)
	add_child(_rays)
	var size_: float = PACK[global_var.touch]
	var center: Vector2 = get_parent().size / 2
	_pack.texture = CardArt.item_art(pack)
	_pack.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pack.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pack.mouse_filter = MOUSE_FILTER_IGNORE
	_pack.size = Vector2.ONE * size_
	_pack.pivot_offset = _pack.size / 2
	_pack.position = from.get_center() - _pack.size / 2
	_pack.scale = Vector2.ONE * (from.size.x / size_)
	add_child(_pack)
	# 牌先藏在卡包后面（画面中间，小、歪着），提到暗层上面
	for i in _cards.size():
		var card = _cards[i]
		card.stop_moving()
		card.visible = false
		card.z_as_relative = false
		card.z_index = Z + 1
		card.position = center
		card.scale = Vector2.ONE * CARD_START
		card.rotation_degrees = TILTS[i % TILTS.size()]
	_cues = [Audio.cue("drop", FALL), Audio.cue("refresh", FALL + SHAKE)]
	_tween = create_tween()
	# 1. 压暗，卡包落到中间；商店跟着暗层一起淡出
	_tween.set_parallel()
	_tween.tween_property(_dim, "modulate:a", 1.0, FALL).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for item in _fade_out:
		_tween.tween_property(item, "modulate:a", 0.0, FALL).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for item in _fade_in:
		_tween.tween_property(item, "modulate:a", 1.0, FALL).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_property(_pack, "position", center - _pack.size / 2 + Vector2(0, -20), FALL).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_pack, "scale", Vector2.ONE * 0.96, FALL).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "_glow", 0.45, FALL)
	# 2. 一晃：左右晃，越晃越小（_wobble），光芒变强
	_tween.chain().tween_method(func(u: float): _pack.rotation_degrees = _wobble(u), 0.0, 1.0, SHAKE)
	_tween.tween_property(self, "_glow", 0.85, SHAKE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "_turn", 9.0, SHAKE)
	# 3. 一闪，牌飞出去（落定时就是平时的大小、位置、不歪），卡包化成光
	_tween.chain().tween_callback(func():
		for card in _cards:
			card.visible = true)
	_tween.tween_property(self, "_flash", 1.0, FLY * 0.3)
	_tween.tween_property(self, "_glow", 1.0, FLY)
	_tween.tween_property(self, "_turn", 18.0, FLY)
	_tween.tween_property(_pack, "modulate", Color(2.4, 2.2, 1.8, 0.0), FLY * 0.7)
	_tween.tween_property(_pack, "scale", Vector2.ONE * 1.14, FLY * 0.7)
	for i in _cards.size():
		var card = _cards[i]
		_tween.tween_property(card, "position", _targets[i], FLY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(card, "scale", Vector2.ONE, FLY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(card, "rotation_degrees", 0.0, FLY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "_flash", 0.0, FLY * 0.5).set_delay(FLY * 0.5)
	_tween.chain().tween_callback(func(): _landed = true)
	# 4. 收尾：暗层、光芒淡出，牌已经在平时的位置
	_tween.chain().tween_property(self, "modulate:a", 0.0, END).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.chain().tween_callback(finish)


func _process(_delta: float) -> void:
	_rays.queue_redraw()


## 一晃的角度（u 从 0 到 1）：先往左，一个半来回，幅度越来越小；正弦本身两头慢、中间快，开头和结尾都是 0
static func _wobble(u: float) -> float:
	return -WOBBLE * pow(1.0 - u, 1.5) * sin(u * TAU * 1.5)


## 牌落定了没有（飞出播完，收尾还没完）
func landed() -> bool:
	return _landed


## 跳到最后：牌放到平时的样子、放回原来的图层，淡出的东西去掉，调 done
func finish() -> void:
	if is_queued_for_deletion():
		return
	Audio.cancel(_cues)
	if _tween:
		_tween.kill()
	for i in _cards.size():
		var card = _cards[i]
		if not is_instance_valid(card):
			continue
		card.visible = true
		card.position = _targets[i]
		card.scale = Vector2.ONE
		card.rotation = 0.0
		card.z_as_relative = true
		card.z_index = 0
	for item in _fade_out:
		if is_instance_valid(item):
			item.modulate.a = 0.0
	for item in _fade_in:
		if is_instance_valid(item):
			item.modulate.a = 1.0
	queue_free()
	if done.is_valid():
		done.call()


## 点一下跳过
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		finish()


## 光芒（卡包后面一圈放射的光）、光晕、闪光
func _draw_rays() -> void:
	var center := _pack.position + _pack.size / 2
	var r: float = _pack.size.x * (0.9 + 0.5 * _glow)
	if _glow > 0:
		for i in 24:
			var a := deg_to_rad(_turn + i * 15.0)
			var w := deg_to_rad(4.0)
			var points := PackedVector2Array([center, center + Vector2.from_angle(a - w) * r, center + Vector2.from_angle(a + w) * r])
			_rays.draw_polygon(points, PackedColorArray([Color(1, 0.87, 0.55, 0.5 * _glow), Color(1, 0.8, 0.45, 0), Color(1, 0.8, 0.45, 0)]))
		for i in 5:
			_rays.draw_circle(center, r * (0.18 + i * 0.09), Color(1, 0.87, 0.55, 0.07 * _glow))
	if _flash > 0:
		for i in 6:
			_rays.draw_circle(center, 60 + i * 90 * _flash, Color(1, 0.96, 0.85, 0.12 * _flash))
