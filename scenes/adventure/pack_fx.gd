class_name PackFx
extends Control
## 打开卡包的动画（docs/plans/adventure-mvp-ui.md 4.3，样稿 mockups/adventure/pack_open.png），约 0.9 秒，点一下随时跳到最后：
## 1. 0–0.3 秒：画面压暗，卡包从手牌那里落到画面中间，后面一圈光芒；
## 2. 0.3–0.55 秒：卡包一晃，圆章发光，光芒变强；
## 3. 0.55–0.85 秒：一闪，几张牌飞向商店的位置（边飞边转正），卡包化成光；
## 4. 0.85–0.9 秒：暗层退掉，换成正式的牌（BuildBoard 上待选的牌，动画时藏着）。
## 逻辑在动画前已经生效（和合成的动画同一个做法）：这里只画，播完调 done。盖住整个页面，挡住点击（点一下跳过）。

const Z := 1300
const FALL := 0.3
const SHAKE := 0.25
const FLY := 0.3
const FADE := 0.05
## 卡包的大小（PC、手机）
const PACK := {false: 380.0, true: 440.0}
const DIM := Color(0.012, 0.02, 0.055, 0.72)

var done := Callable()
var _dim := ColorRect.new()
var _rays := Control.new()
var _pack := TextureRect.new()
var _flyers: Array[CardFace] = []
var _tween: Tween
## 光芒：亮度（0–1）、转的角度；闪光：亮度
var _glow := 0.0
var _turn := 0.0
var _flash := 0.0


## 在 page 上播：pack 是卡包的 id，from 是手牌里那张卡包在画布上的范围，cards 是摆出来的牌（id），
## targets 是它们落下的中心，card_scale 是落下时的大小；播完（或点一下跳过）调 on_done
static func play(page: Control, pack: String, from: Rect2, cards: Array, targets: Array, card_scale: float, on_done: Callable) -> PackFx:
	var fx := PackFx.new()
	fx.done = on_done
	page.add_child(fx)
	fx._start(pack, from, cards, targets, card_scale)
	return fx


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_as_relative = false
	z_index = Z


func _start(pack: String, from: Rect2, cards: Array, targets: Array, card_scale: float) -> void:
	_dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_dim.mouse_filter = MOUSE_FILTER_IGNORE
	_dim.color = Color(DIM, 0)
	add_child(_dim)
	_rays.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_rays.mouse_filter = MOUSE_FILTER_IGNORE
	_rays.draw.connect(_draw_rays)
	add_child(_rays)
	var size_: float = PACK[global_var.touch]
	var center: Vector2 = get_parent().size / 2
	_pack.texture = CardFace.item_art(pack)
	_pack.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pack.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pack.mouse_filter = MOUSE_FILTER_IGNORE
	_pack.size = Vector2.ONE * size_
	_pack.pivot_offset = _pack.size / 2
	_pack.position = from.get_center() - _pack.size / 2
	_pack.scale = Vector2.ONE * (from.size.x / size_)
	add_child(_pack)
	for i in cards.size():
		var face := CardFace.new()
		face.show_cards(cards[i] if CardDB.card(cards[i]).type == "character" else "", "" if CardDB.card(cards[i]).type == "character" else cards[i])
		face.display_scale = card_scale
		face.position = center
		face.scale = Vector2.ONE * 0.4
		face.rotation_degrees = [-16.0, 5.0, 17.0, -8.0][i % 4]
		face.visible = false
		add_child(face)
		_flyers.append(face)
	_tween = create_tween()
	# 1. 压暗，卡包落到中间
	_tween.set_parallel()
	_tween.tween_property(_dim, "color:a", DIM.a, FALL)
	_tween.tween_property(_pack, "position", center - _pack.size / 2 + Vector2(0, -20), FALL).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_pack, "scale", Vector2.ONE * 0.96, FALL).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "_glow", 0.45, FALL)
	# 2. 一晃，光芒变强
	_tween.chain().tween_property(_pack, "rotation_degrees", -5.0, SHAKE * 0.4)
	_tween.tween_property(self, "_glow", 0.85, SHAKE)
	_tween.tween_property(self, "_turn", 9.0, SHAKE)
	_tween.chain().tween_property(_pack, "rotation_degrees", 3.0, SHAKE * 0.6)
	# 3. 一闪，牌飞出去，卡包化成光
	_tween.chain().tween_callback(func():
		for face in _flyers:
			face.visible = true)
	_tween.tween_property(self, "_flash", 1.0, FLY * 0.3)
	_tween.tween_property(self, "_glow", 1.0, FLY)
	_tween.tween_property(self, "_turn", 18.0, FLY)
	_tween.tween_property(_pack, "modulate", Color(2.4, 2.2, 1.8, 0.0), FLY)
	_tween.tween_property(_pack, "scale", Vector2.ONE * 1.14, FLY)
	for i in _flyers.size():
		var face := _flyers[i]
		_tween.tween_property(face, "position", targets[i], FLY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(face, "scale", Vector2.ONE, FLY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(face, "rotation_degrees", 0.0, FLY)
	_tween.chain().tween_property(self, "_flash", 0.0, FADE)
	# 4. 暗层退掉
	_tween.tween_property(_dim, "color:a", 0.0, FADE)
	_tween.tween_property(self, "_glow", 0.0, FADE)
	_tween.chain().tween_callback(finish)


func _process(_delta: float) -> void:
	_rays.queue_redraw()


## 跳到最后：去掉动画，换成正式的牌
func finish() -> void:
	if is_queued_for_deletion():
		return
	if _tween:
		_tween.kill()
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
