extends Node2D
## 手牌：一排，居中排开，牌贴着这一排的底；张数不设上限（样稿 design-workspace/mockups/shop/hand_mid_*.png、hand_many_*.png）：
## 牌少时是布阵界面给的大小（card_scale）；放不下时先整排缩小，最多到 SHRINK 倍、并排；还放不下再叠压（右边的压住左边的），
## 每张至少露出约七成，而且居中的卡名完整（按这一手里最长的名字算）；再多就继续缩小，最多到 SHRINK_MORE 倍。
## 手牌里带装备的角色，那件装备的牌叠在后面、往右上错开一点露出边框（card.gd 的 set_behind），不多占宽度。
## 这一排的位置和牌少时的大小由布阵界面按布局给出（layout）；拖动时这一排是"放回手牌"的区域（row_rect）。
## 按住排法（hold，冒险模式按 E 卖手牌时）：之后少了牌也不重新居中，右边的牌各往左挪一格，下一张正好到指针下；
## 指针离开这一排、牌比按住时多、重新布局时放开，再居中排。

const GAP := 18.0
const SHRINK := 0.8
const SHRINK_MORE := 0.68
## 叠压时每张至少露出的比例（卡名长的露出更多，见 _visible_part）
const VISIBLE := 0.7
const DEFAULT_CARD_MOVE_SPEED = 0.1
## 整理手牌时卡牌移到新位置的时长
const SORT_TIME := 0.14

var player_hand = []
## 牌少时的缩放（完整卡），也决定这一排的高
var card_scale := 0.6
## 现在的缩放（牌多时比 card_scale 小）
var shown_scale := 0.6
var _top := 800.0
var _left := 40.0
var _right := 1880.0
## 按住的排法（arrangement 的结果加张数 count）；空的是照常居中排
var _held := {}


## 手牌一行的位置：顶边 top，左右范围 [left, right]，牌少时的缩放 hand_scale
func layout(top: float, left: float, right: float, hand_scale: float) -> void:
	_top = top
	_left = left
	_right = right
	card_scale = hand_scale
	_held = {}
	update_hand_positions(0)


## 按住现在的排法（已经按住的不变）
func hold() -> void:
	if _held.is_empty():
		_held = arrangement()
		_held.count = player_hand.size()


## 指针离开这一排：放开，重新居中排
func _input(event: InputEvent) -> void:
	if not _held.is_empty() and event is InputEventMouseMotion and not row_rect().has_point(get_global_mouse_position()):
		_held = {}
		update_hand_positions(SORT_TIME)


## 手牌这一排在画布上的范围（拖动时的"放回手牌"区域），上下各多出一点
func row_rect() -> Rect2:
	return Rect2(_left, _top - 12, _right - _left, BoardLayout.card_height(card_scale, false) + 24)


## 放进手牌的第 index 张（超出范围就放在最后）；已经在手牌里的先拿出来，等于换位置
func insert_card(card, index: int, speed) -> void:
	card.face.shadow = true
	card.set_behind(true)
	player_hand.erase(card)
	player_hand.insert(clampi(index, 0, player_hand.size()), card)
	update_hand_positions(speed)


## 放在手牌最后；已经在手牌里的放回它的位置
func add_card_to_hand(card, speed):
	card.face.shadow = true
	card.set_behind(true)
	if card not in player_hand:
		player_hand.append(card)
		update_hand_positions(speed)
	else:
		card.set_look(shown_scale, false)
		card.move_to(card.starting_position, DEFAULT_CARD_MOVE_SPEED)


## 整理手牌：按图鉴的默认顺序（卡牌序号，角色在前、装备在后）；合并过的卡按角色算
func sort_hand() -> void:
	player_hand.sort_custom(func(a, b): return _number(a) < _number(b))
	update_hand_positions(SORT_TIME)


func _number(card) -> int:
	return CardDB.card(card.card_id if card.card_id else card.equip_id).no


func remove_card_from_hand(card):
	if card in player_hand:
		player_hand.erase(card)
		card.face.shadow = false
		card.set_behind(false)
		update_hand_positions(DEFAULT_CARD_MOVE_SPEED)


## 这一手牌的排法：缩放 scale、相邻两张的间距 step、第一张的左边 x0（相对这一排的左边）；按住时（hold）是按住的那个
func arrangement() -> Dictionary:
	if not _held.is_empty():
		return _held
	var count := maxi(1, player_hand.size())
	var room := _right - _left
	var last := maxi(1, count - 1)
	var visible_part := _visible_part()
	var scale := minf(card_scale, maxf(SHRINK * card_scale, (room - (count - 1) * GAP) / count / CardFace.WIDTH))
	var width := CardFace.WIDTH * scale
	var step := minf(width + GAP, (room - width) / last)
	if step < visible_part * width:
		scale = maxf(SHRINK_MORE * card_scale, room / (1 + visible_part * (count - 1)) / CardFace.WIDTH)
		width = CardFace.WIDTH * scale
		step = minf(width + GAP, (room - width) / last)
	return {"scale": scale, "step": step, "x0": (room - (step * (count - 1) + width)) / 2}


## 叠压时每张至少露出的比例：七成，而且从左边到居中的卡名右端都露出来（按这一手里最长的名字算）
func _visible_part() -> float:
	var longest := 0.0
	for card in player_hand:
		longest = maxf(longest, CardFace.name_width(card.card_id if card.card_id else card.equip_id))
	return maxf(VISIBLE, (CardFace.WIDTH / 2 + longest / 2 + 6) / CardFace.WIDTH)


## 按排法摆好：牌贴着这一排的底，右边的压住左边的
func update_hand_positions(speed):
	if not _held.is_empty() and player_hand.size() > _held.count:
		_held = {}  # 牌比按住时多了：放开
	if player_hand.is_empty():
		return
	var plan := arrangement()
	shown_scale = plan.scale
	var size := Vector2(CardFace.WIDTH, BoardLayout.card_height(1, false)) * shown_scale
	var bottom := _top + BoardLayout.card_height(card_scale, false)
	for i in player_hand.size():
		var card = player_hand[i]
		card.set_look(shown_scale, false)
		var target := Vector2(_left + plan.x0 + i * plan.step + size.x / 2, bottom - size.y / 2)
		card.z_index = i
		card.old_z_index = i
		card.starting_position = target
		card.move_to(target, speed)
