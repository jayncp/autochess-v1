class_name BadgeLayer
extends Node2D
## 战斗中的飘字层：飘字压在卡图上、跟着卡移动。同一张卡上后弹出的在原位，先弹出的往上推一格。

## 飘字跟着战斗速度加快，但再快也至少停这么多秒（真实时间），看得见
const MIN_LIFE := 0.45
const MAX_SPEED := FloatBadge.LIFE / MIN_LIFE


func add(card: Node2D, badge: FloatBadge, speed: float) -> void:
	for other: FloatBadge in get_children():
		if other.card == card:
			other.push += FloatBadge.STACK
	badge.card = card
	badge.display_scale = card.face.display_scale
	badge.speed = minf(speed, MAX_SPEED)
	add_child(badge)


## 由外面的钟推 seconds 秒（1 倍速；多人的回放，这一层自己的 _process 关着）；rate 是现在放几倍，太快时飘字照样不跟着
func advance(seconds: float, rate: float) -> void:
	for badge: FloatBadge in get_children():
		badge.speed = minf(rate, MAX_SPEED) / rate
		badge._process(seconds)


func clear() -> void:
	for badge in get_children():
		badge.queue_free()
