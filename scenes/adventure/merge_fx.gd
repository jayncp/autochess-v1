class_name MergeFx
extends Node2D
## 三张合成的动画（docs/design/ui.md 6.8，样稿 design-workspace/mockups/merge/）：约 0.6 秒，不挡操作——
## 逻辑在动画开始前已经生效（金币、商店、"已有"都是合成后的数），这里只动卡牌节点：
## 1. 0–0.12 秒：另外两张亮起（买来的那张从商店弹起）；
## 2. 0.12–0.28 秒：沿弧线飞到落点（最靠前那张的位置），带两道残影；
## 3. 0.28–0.40 秒：叠在落点，一团金光收拢，飞过来的两张淡掉；
## 4. 0.40–0.60 秒：落点那张换成觉醒的卡面，放大再落回，一圈金光散开。
## 合成的声音最响的一下对在第 4 段换成觉醒卡面的那一刻。
## 飞的两张是从手牌、队列、商店里拿下来的节点（状态里已经没有它们了），播完就去掉。落点那张一直是页面上的正式节点，
## 播放中又有操作重新摆卡时它照常移动、换卡面（动画不会把它换回去）；播放中被卖掉、清掉也行（回调里只拿着它的弱引用），动画照常收尾。

const LIFT := 0.12
const FLY := 0.16
const GATHER := 0.12
const POP := 0.2
## 飞行的弧线最高抬多少（离得近的抬得少）
const ARC := 160.0
const POP_SCALE := 1.15
const GOLD := Color(1, 0.84, 0.47)

## 金光：radius 是外圈半径，strength 是亮度（0–1），ring 为真时是一圈光（散开），否则是一团（收拢）
var radius := 60.0:
	set(value):
		radius = value
		queue_redraw()
var strength := 0.0:
	set(value):
		strength = value
		queue_redraw()
var ring := false


## 在 board 上播一次合成：landing 是落点的卡牌节点（已经是觉醒后的样子），flyers 是要飞过去的节点，
## awakened 是觉醒牌的 id，delay 秒之后开始（一次得到几张牌时等触发合成的那张到位）
static func play(board: Node2D, landing: Node2D, flyers: Array, awakened: String, delay := 0.0) -> void:
	if not is_instance_valid(landing):
		for flyer in flyers:
			flyer.queue_free()
		return
	var fx := MergeFx.new()
	fx.z_index = 900
	board.add_child(fx)
	fx._run(landing, flyers, awakened, delay)


func _run(landing: Node2D, flyers: Array, awakened: String, delay: float) -> void:
	var target: Vector2 = landing.card_slot_card_is_in.position if landing.card_slot_card_is_in else landing.starting_position
	position = target
	# 落点那张先显示原来的卡面，到第 4 段再换成觉醒的
	var base := CardDB.base_id(awakened)
	if landing.card_id == awakened:
		load_card.show_cards(landing, base, landing.equip_id, landing.tags)
	# 回调里不直接拿着落点那张：它播放中可能被卖掉、清掉，拿着已经删掉的节点调回调会报错
	var landed: WeakRef = weakref(landing)
	for flyer in flyers:
		flyer.z_index = 800
		flyer.face.glow = true
	Audio.cue("merge", delay + LIFT + FLY + GATHER)
	var tween := create_tween()
	tween.tween_interval(delay)
	# 1. 亮起，买来的那张弹起
	tween.tween_interval(LIFT)
	for flyer in flyers:
		if flyer.bought:
			tween.parallel().tween_property(flyer, "position:y", flyer.position.y - 24, LIFT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 2. 沿弧线飞到落点
	tween.tween_callback(func():
		for flyer in flyers:
			if is_instance_valid(flyer):
				_fly(flyer, flyer.position, target))
	tween.tween_interval(FLY)
	# 3. 叠在一起，金光收拢；飞过来的淡掉
	tween.tween_callback(func():
		for flyer in flyers:
			if is_instance_valid(flyer):
				flyer.create_tween().tween_property(flyer, "modulate:a", 0.0, GATHER))
	tween.tween_property(self, "strength", 1.0, GATHER * 0.5).from(0.0)
	tween.parallel().tween_property(self, "radius", 40.0, GATHER).from(140.0)
	# 4. 觉醒的卡面，放大再落回，一圈金光散开
	tween.tween_callback(func():
		for flyer in flyers:
			if is_instance_valid(flyer):
				flyer.queue_free()
		var card = landed.get_ref()
		if card:
			if card.card_id == base:
				load_card.show_cards(card, awakened, card.equip_id, card.tags)
			card.scale = Vector2.ONE * POP_SCALE
			card.create_tween().tween_property(card, "scale", Vector2.ONE, POP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ring = true)
	tween.tween_property(self, "radius", 220.0, POP).from(60.0)
	tween.parallel().tween_property(self, "strength", 0.0, POP).from(0.9)
	tween.tween_callback(queue_free)


## 沿一条往上拱的弧线飞过去（距离越远拱得越高，最高 ARC），缩到落点的大小
func _fly(flyer: Node2D, from: Vector2, to: Vector2) -> void:
	var lift := minf(ARC, from.distance_to(to) * 0.25)
	flyer.stop_moving()
	flyer.create_tween().tween_method(func(u: float):
		if is_instance_valid(flyer):
			flyer.position = from.lerp(to, u) - Vector2(0, sin(PI * u) * lift), 0.0, 1.0, FLY).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _draw() -> void:
	if strength <= 0:
		return
	if ring:
		for i in 4:
			draw_arc(Vector2.ZERO, radius - i * 6, 0, TAU, 64, Color(GOLD, strength * (0.6 - i * 0.13)), 6 - i, true)
		return
	for i in 6:
		var r := radius * (1.0 - i * 0.15)
		draw_circle(Vector2.ZERO, r, Color(GOLD, strength * 0.12))
