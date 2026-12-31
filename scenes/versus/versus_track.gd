class_name VersusTrack
extends RoundTrack
## 多人的回合进度（这一局的概况 VersusStatus）：打过的回合是赢、平、输，下面是那一回合对手的小头像（座位的颜色，打的是镜像时紫圈；
## 出局了的照常画）；以后的标天赋、拍卖。多人没有固定的回合数：至少画到第 LEAST 回合，再往后总是多画 AHEAD 个；一行放不下就换行。

const LEAST := 15
const AHEAD := 4
## 一格比图标宽多少
const SPACE := {false: 22.0, true: 24.0}
const FACE := {false: 38.0, true: 42.0}

## 回合 -> 那一回合对手的头像
var faces := {}


## turn 现在的回合；past 打过的 [{turn, foe, mirror, result}]；avatars 每个座位的头像；talent_turns、auctions 是有天赋、拍卖的回合
func show_turns(turn: int, past: Array, avatars: Array, talent_turns: Array, auctions: Array) -> void:
	var touch: bool = global_var.touch
	rounds = maxi(LEAST, turn + AHEAD)
	current = turn
	marks = range(1, rounds + 1).map(func(r): return "talent" if r in talent_turns else ("auction" if r in auctions else ""))
	finale = []
	results = range(1, turn).map(func(_r): return "")
	foot = FACE[touch] + 12
	icon = StatusPanel.TRACK_ICON[touch]
	min_step = icon + SPACE[touch]
	for entry in past:
		results[entry.turn - 1] = entry.result
		var face := VersusFace.make(avatars[entry.foe], FACE[touch], entry.foe, null, entry.mirror)
		face.name = "Foe%d" % entry.turn
		add_child(face)
		faces[entry.turn] = face


func _notification(what: int) -> void:
	if what != NOTIFICATION_RESIZED:
		return
	for r in faces:
		var box := cell(r)
		var face: VersusFace = faces[r]
		face.size = face.custom_minimum_size
		face.position = Vector2(box.get_center().x - face.size.x / 2, box.end.y - foot)
