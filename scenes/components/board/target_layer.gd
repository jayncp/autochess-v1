class_name TargetLayer
extends ZoneLayer
## 点选目标的一层（冒险模式对着目标用的效果牌、特殊事件的，docs/design/ui.md 6.9）：
## 由 BuildBoard.start_pick 打开、关掉。同样压暗、画出能选的目标（区域，写法见 ZoneLayer；已经选了的牌是 style chosen），
## 没有跟手的小卡和大图；上面一行提示：一个小图（调用的地方给：效果牌的小卡面 card_icon、事件的图标 texture_icon）、
## 提示的字（"选一个目标"）、右边一个叉（点了取消，cancelled）。这一行在安全区上沿往下一点，挡住能选的目标时往下挪到不挡的地方。
## 点哪个目标、取消由 BuildBoard 处理（point、zone_at、on_close）。

## 点选目标时点了提示右边的叉
signal cancelled

## 效果牌的小卡面多大、事件的图标多大
const HINT_SCALE := 0.26
const HINT_ICON := 96.0
## 提示那一行：小图和字条、字条和叉之间的空，往下挪时一步多少
const HINT_GAP := 20.0
const HINT_STEP := 8.0

## 提示右边的叉（点了是 cancelled；BuildBoard 在 _input 里先问 on_close）
var close_button: HitButton
## 提示里的小图（左上角摆，大小是 size）和提示的翻译 key
var _icon: Control
var _hint := "ui.pick.target"
## 提示那一行（小图、字条、叉）的范围
var _hint_row := Rect2()


## 打开：zones 是能选的目标（区域的 target 是目标的位置），bounds 是安全区，icon 是提示里的小图（card_icon、texture_icon），hint 是提示的翻译 key
static func open(parent: Node, zones_: Array, bounds: Rect2, icon: Control, hint := "ui.pick.target") -> TargetLayer:
	var layer := TargetLayer.new()
	layer._hint = hint
	layer.zones = zones_
	layer._bounds = bounds
	layer._build(icon)
	parent.add_child(layer)
	return layer


## 效果牌的提示那一行在安全区上沿往下 EDGE 时的中线（小卡面最高）：拖效果牌到手牌里的目标上停够之后的那一句也放在这里（DragLayer）
static func hint_center_y(bounds: Rect2) -> float:
	return bounds.position.y + EDGE + maxf(BoardLayout.card_height(HINT_SCALE, false), Dialog.CLOSE_SIZE) / 2


## 提示里的小图：一张卡的小卡面（效果牌）
static func card_icon(id: String) -> Control:
	var card := CardFace.new()
	card.show_cards(id, "")
	card.display_scale = HINT_SCALE
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size = card.get_size()
	card.position = holder.size / 2
	holder.add_child(card)
	return holder


## 提示里的小图：一个图标（事件）
static func texture_icon(texture: Texture2D) -> Control:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size = Vector2.ONE * HINT_ICON
	icon.pivot_offset = icon.size / 2
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


## 压暗、区域、上面一行提示（小图、字条、叉）
func _build(icon: Control) -> void:
	_add_dim_and_marks()
	_marks.draw.connect(_draw_hint)
	_icon = icon
	add_child(_icon)
	close_button = HitButton.make(Dialog.CLOSE_ICON, Dialog.CLOSE_SIZE)
	close_button.name = "CancelPick"
	close_button.size = Vector2.ONE * Dialog.CLOSE_SIZE
	close_button.pressed.connect(func(): cancelled.emit())
	add_child(close_button)
	resized.connect(_update_dim)
	resized.connect(_place_hint)
	_place_hint()
	_update_dim()


## 指针移到 p：指针下的区域发光
func point(p: Vector2) -> void:
	var target := zone_at(p)
	if target != hot:
		hot = target
		_marks.queue_redraw()


## 提示的那一行（小图、字条、叉）：水平居中，安全区上沿往下一点；挡住能选的目标（叉算上手机上的点击范围）时一步步往下挪，
## 挪到底也不行就放回上面。小图在字条的左边，叉在右边
func _place_hint() -> void:
	var card := _icon.size
	var pill := _pill_size()
	var close := Dialog.CLOSE_SIZE
	var width := card.x + HINT_GAP + pill.x + HINT_GAP + close
	var height := maxf(card.y, maxf(pill.y, close))
	var left := _bounds.get_center().x - width / 2
	var first := _bounds.position.y + EDGE
	var top := first
	while _hint_blocks(Rect2(left, top, width, height)) and top + height + HINT_STEP <= _bounds.end.y:
		top += HINT_STEP
	if _hint_blocks(Rect2(left, top, width, height)):
		top = first
	_hint_row = Rect2(left, top, width, height)
	var center := Vector2(left + card.x / 2, top + height / 2)
	_icon.position = center - card / 2
	close_button.position = Vector2(_hint_row.end.x - close, top + (height - close) / 2)
	_marks.queue_redraw()


## 提示那一行放在 row 时挡不挡能选的目标（叉的点击范围算进去）
func _hint_blocks(row: Rect2) -> bool:
	var pad := close_button.hit_pad if close_button else Vector2.ZERO
	var hit := Rect2(Vector2(row.end.x - Dialog.CLOSE_SIZE, row.get_center().y - Dialog.CLOSE_SIZE / 2) - pad, Vector2.ONE * Dialog.CLOSE_SIZE + pad * 2)
	return zones.any(func(zone): return zone.rect.intersects(row) or zone.rect.intersects(hit))


## p 在不在提示的叉上（手机上算扩大的点击范围）
func on_close(p: Vector2) -> bool:
	return close_button != null and close_button._has_point(p - close_button.position)


## 提示的字条的大小
func _pill_size() -> Vector2:
	var width := UiStyle.SERIF_TITLE.get_string_size(tr(_hint), HORIZONTAL_ALIGNMENT_LEFT, -1, HOT_LABEL_SIZE).x
	return Vector2(width + 60, HOT_LABEL_SIZE * 1.25 + 20)


func _draw_hint() -> void:
	var pill := _pill_size()
	var at := Vector2(_hint_row.position.x + _icon.size.x + HINT_GAP, _hint_row.get_center().y - pill.y / 2)
	_pill(_marks, Rect2(at, pill), tr(_hint), HOT_LABEL_SIZE, Color(0.03, 0.04, 0.094, 0.92), Color("ffe7a8"), Color(UiStyle.GOLD, 0.7), false)
