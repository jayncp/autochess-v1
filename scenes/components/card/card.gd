extends Node2D
## 卡牌：拖放、悬停、动画用这个根节点；卡面由子节点 face（CardFace）画。用 load_card.generate 生成。

## 鼠标进入、离开卡牌（布阵界面用来悬停看卡）
signal hovered(card)
signal hovered_off(card)

## 卡牌身份：角色和装备的 id，空字符串表示没有；加成的标签 {card: 角色的, equip: 装备的}（CardTags，冒险模式的牌才有）
var card_id := ""
var equip_id := ""
var tags := {}
## 在手牌里的位置（放回手牌时回到这里）
var starting_position
## 所在的卡位，不在卡位上为 null
var card_slot_card_is_in
## 平时的图层（拖动时临时提到最上面，放下后恢复）
var old_z_index
## 敌方的卡，不能拖动
var is_enemy_card = false

## 手牌里带装备的角色：那件装备的牌叠在后面、往右上错开 BEHIND 露出边框（稍暗）；没有为 null（set_behind）
var behind: CardFace
const BEHIND := 16.0
const BEHIND_TINT := Color(0.68, 0.68, 0.72)

## 卡面（第一次取时记下来：阵亡烧散时卡面会被挪进 CanvasGroup）
var face: CardFace:
	get:
		if not _face:
			_face = $face
		return _face
var _face: CardFace
## move_to 要去的位置
var _target := Vector2.ZERO


func _ready() -> void:
	# 点击区域和卡面一样大
	$Area2D/CollisionShape2D.shape.size = face.get_size()
	# 布阵界面接收悬停信号（战斗界面不用）
	if get_parent().has_method("connect_card_signals"):
		get_parent().connect_card_signals(self)


## 移动到 target（动画）；新的移动会取代还没走完的
func move_to(target: Vector2, duration: float) -> void:
	stop_moving()
	_target = target
	if duration <= 0:
		position = target
		return
	var tween := create_tween()
	tween.tween_property(self, "position", target, duration)
	set_meta("tween", tween)


## 落点：正在移动时（move_to，飞进手牌也是去 move_to 给的位置）是要去的位置，否则就是现在的位置
func destination() -> Vector2:
	return _target if has_meta("tween") and get_meta("tween").is_running() else position


## 停下正在进行的移动（比如被拿起来拖动时）
func stop_moving() -> void:
	if has_meta("tween"):
		get_meta("tween").kill()
		remove_meta("tween")


## 外观：显示缩放、是否紧凑卡；点击区域跟着卡面大小变
func set_look(display_scale: float, compact: bool) -> void:
	if face.display_scale == display_scale and face.compact == compact:
		return
	face.display_scale = display_scale
	face.compact = compact
	_fit_behind()


## 手牌里带装备的角色叠着那件装备的牌（on 为真且带装备时）；点击区域连露出的边框一起算
func set_behind(on: bool) -> void:
	if on and card_id and equip_id:
		if behind == null:
			behind = CardFace.new()
			behind.modulate = BEHIND_TINT
			add_child(behind)
			move_child(behind, 0)
		behind.show_cards("", equip_id, {"equip": tags.get("equip", [])})
	elif behind:
		behind.queue_free()
		behind = null
	_fit_behind()


func _fit_behind() -> void:
	var shape: CollisionShape2D = $Area2D/CollisionShape2D
	shape.shape.size = face.get_size()
	shape.position = Vector2.ZERO
	if behind:
		behind.display_scale = face.display_scale
		behind.compact = face.compact
		behind.position = Vector2(BEHIND, -BEHIND)
		shape.shape.size += Vector2.ONE * BEHIND
		shape.position = Vector2(BEHIND, -BEHIND) / 2


func _on_area_2d_mouse_entered() -> void:
	hovered.emit(self)


func _on_area_2d_mouse_exited() -> void:
	hovered_off.emit(self)
