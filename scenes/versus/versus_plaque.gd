class_name VersusPlaque
extends RunPlaque
## 多人备战页左下角的牌子（样稿 mockups/versus/build_default）：和冒险的一样，回合写"第 N 回合"（没有固定的回合数），
## 拍卖的回合记号是"拍卖"（紫圈的拍卖槌 round_auction），生命换成头像圈（弧长是生命）和 100 制的数。观战时是所看的那个人的。
## info 里另有：seat（第几个座位）、avatar、life（0–100）。

const FACE := {false: 62.0, true: 70.0}

var _face := VersusFace.new()


func _init() -> void:
	super()
	_face.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_face)


func show_info(info_: Dictionary) -> void:
	super(info_)
	_face.show_face(info.avatar, info.seat, info.life)


func _beating() -> bool:
	return false


func _life_height() -> float:
	return FACE[global_var.touch] + 36


## "第 9 回合"：数字大，两边小
func _draw_number(y: float) -> void:
	var number := str(info.turn)
	var big: int = (40 if global_var.touch else 36) if info.turn < 10 else (36 if global_var.touch else 32)
	var parts := tr("ui.versus.turn").split("%d")
	var small := 17
	var number_w := UiStyle.SANS_BOLD.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var widths := Array(parts).map(func(part): return UiStyle.SERIF_HEAVY.get_string_size(part.strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, small).x)
	var x: float = (size.x - number_w - widths[0] - widths[1] - 4) / 2
	var baseline := y + 38
	draw_string(UiStyle.SERIF_HEAVY, Vector2(x, baseline), parts[0].strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 0.94, 0.84, 0.75))
	x += widths[0] + 2
	draw_string_outline(UiStyle.SANS_BOLD, Vector2(x, baseline), number, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 6, Color.BLACK)
	draw_string(UiStyle.SANS_BOLD, Vector2(x, baseline), number, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color.WHITE)
	draw_string(UiStyle.SERIF_HEAVY, Vector2(x + number_w + 2, baseline), parts[1].strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 0.94, 0.84, 0.75))


func _tag_text(mark: String) -> String:
	return "ui.versus.auction" if mark == "auction" else super(mark)


func _draw_life(top: float) -> void:
	var d: float = FACE[global_var.touch]
	_face.size = Vector2.ONE * d
	_face.position = Vector2((size.x - d) / 2, top)
	UiDraw.centered(self, UiStyle.SANS_BOLD, str(info.life), Vector2(size.x / 2, top + d + 18), 30, VersusLook.life_color(info.life), Color.BLACK)
