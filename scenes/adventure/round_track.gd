class_name RoundTrack
extends Control
## 一局的回合进度（这一局的概况、结算页共用；样稿 mockups/adventure/build_status_*.png、result_out_*.png）：一个回合一个节点，
## 只有图形和回合数。打过的是赢、平、输的图形（中间连一条金线），这一回合金圈，以后的是有什么（天赋、事件、最终对手，普通的是小菱形）；
## 收尾的几个回合垫一块暗红的底。ended 为真时一局已经结束，没有"这一回合"，没打到的淡一些。数都问 AdventureRun（或它的 summary），
## 对局记录的页面按记录的概况填（show_record）。冒险的总是一行；给了 min_step 时一行放不下就换行（多人的 VersusTrack）。


## 回合数、每个回合有什么（AdventureRun.round_mark）、是不是收尾、打过的结果、这一回合（0 是一局已经结束）
var rounds := 20
var marks: Array = []
var finale: Array = []
var results: Array = []
var current := 0
## 节点图形的边长
var icon := 44.0
## 一格至少多宽，窄了就换行；0 是不换行
var min_step := 0.0
## 每一行的回合数下面另留多高（VersusTrack 放对手的头像）
var foot := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## 有 width 宽时一行放几格
func columns(width: float) -> int:
	return rounds if min_step <= 0 or width >= rounds * min_step else maxi(1, floori(width / min_step))


## 按 width 宽定下要多高
func fit(width: float) -> void:
	custom_minimum_size.y = ceili(float(rounds) / columns(width)) * (icon + 40 + foot)


## 第 r 回合那一格的左上角和大小
func cell(r: int) -> Rect2:
	var per := columns(size.x)
	var box := Vector2(size.x / per, size.y / ceili(float(rounds) / per))
	return Rect2(Vector2((r - 1) % per, (r - 1) / per) * box, box)


## 按这一局填；ended 为真时没有"这一回合"
func show_run(run: AdventureRun, ended := false) -> void:
	rounds = run.rounds()
	marks = range(1, rounds + 1).map(func(r): return run.round_mark(r))
	finale = range(1, rounds + 1).map(func(r): return run.is_finale(r))
	results = run.results.duplicate()
	current = 0 if ended else run.player.turn
	custom_minimum_size.y = icon + 40
	queue_redraw()


## 按对局记录的概况填（RunRecord.overview）：回合表按记录的难度现读；没有这个难度时只画到记到的回合、没有标记。
## 一局已经结束（没有"这一回合"）；没记到的回合（从中途记起的记录）画成普通的回合
func show_record(info: Dictionary) -> void:
	var rules := RunConfig.load_adventure(info.difficulty) if RunConfig.has_difficulty(info.difficulty) else {}
	rounds = rules.rounds.size() if rules else maxi(info.turn, info.results.size())
	marks = range(1, rounds + 1).map(func(r): return AdventureRun.mark_in(rules, r) if rules else "")
	finale = range(1, rounds + 1).map(func(r): return AdventureRun.finale_in(rules, r) if rules else false)
	results = info.results.duplicate()
	current = 0
	custom_minimum_size.y = icon + 40
	queue_redraw()


func _draw() -> void:
	if marks.is_empty():
		return
	var per := columns(size.x)
	var step := size.x / per
	var x_of := func(r: int) -> float: return step * ((r - 1) % per + 0.5)
	var y_of := func(r: int) -> float: return cell(r).position.y + icon / 2 + 6
	# 收尾的底
	var first := finale.find(true)
	if first >= 0:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.4, 0.08, 0.12, 0.45)
		box.border_color = Color(1, 0.42, 0.33, 0.45)
		box.set_border_width_all(1)
		box.set_corner_radius_all(8)
		var left: float = x_of.call(first + 1) - step / 2 + 4
		draw_style_box(box, Rect2(left, 0, size.x - left, size.y))
	# 连线：打过的到这一回合是金色，以后的淡
	var reached := results.size() + (1 if current else 0)
	for r in range(1, rounds):
		if r % per == 0:
			continue
		var y: float = y_of.call(r)
		var done := r + 1 <= reached
		draw_line(Vector2(x_of.call(r) + icon * 0.4, y), Vector2(x_of.call(r + 1) - icon * 0.4, y),
			Color(UiStyle.GOLD, 0.85) if done else Color(1, 1, 1, 0.12), 2.5 if done else 1.5)
	for r in range(1, rounds + 1):
		var center := Vector2(x_of.call(r), y_of.call(r))
		var past: bool = r <= results.size() and results[r - 1] != ""
		var now := r == current
		var name: String = "round_" + (results[r - 1] if past else (marks[r - 1] if marks[r - 1] != "" else "normal"))
		var s := icon if past or marks[r - 1] != "" or now else icon * 0.62
		if now:
			draw_circle(center, icon * 0.62, Color(1, 0.84, 0.47, 0.25), true, -1, true)
			draw_arc(center, icon * 0.6, 0, TAU, 40, UiStyle.GOLD, 3, true)
		var alpha := 0.45 if current == 0 and not past else 1.0
		draw_texture_rect(RunLook.icon_of(name), Rect2(center - Vector2.ONE * s / 2, Vector2.ONE * s), false, Color(1, 1, 1, alpha))
		var text := str(r)
		var font_size := 22 if now else 19
		var width := UiStyle.SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var color := UiStyle.GOLD if now else Color(1, 1, 1, 0.8 * alpha)
		draw_string(UiStyle.SANS_BOLD, Vector2(center.x - width / 2, cell(r).end.y - foot - 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
