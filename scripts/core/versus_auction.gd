class_name VersusAuction
extends RefCounted
## 多人的一次拍卖（docs/plans/multiplayer.md 2.7）：摆出来的牌、谁领先、出多少、每张什么时候结束。纯逻辑。
## 只管出价的规则；付钱、发牌、分剩下的由 VersusRun 做。时刻都是 VersusRun 的钟（秒）。

## 每张牌 {card, leader: 领先的座位（没有是 -1）, price: 领先的人出的价, ends: 什么时候结束, random: 没人出价、结束时随机分到的}
var cards: Array = []
## 规则的 auction：{seconds, extend, max, result}
var rules: Dictionary
var started := 0.0


func _init(ids: Array, auction_rules: Dictionary, now: float) -> void:
	rules = auction_rules
	started = now
	for id in ids:
		cards.append({"card": id, "leader": -1, "price": 0, "ends": now + rules.seconds, "random": false})


## 从牌库抽 count 张摆出来（抽到就拿走）：type、star 的，先不同种，不够再重复；这个星级的都抽完了用低一星的补
static func draw(pool: CardPool, type: String, star: int, count: int) -> Array:
	var ids := []
	while star > 0 and ids.size() < count:
		var keep := CardPool.card_filter({"type": type, "star": star})
		var found := pool.draw_distinct(count - ids.size(), keep)
		for id in found:
			pool.take(id)
		ids.append_array(found)
		if found.is_empty():
			star -= 1
	return ids


## 座位领先着哪一张，没有是 -1
func leading(seat: int) -> int:
	for i in cards.size():
		if cards[i].leader == seat:
			return i
	return -1


## 第 i 张现在再出要出多少
func next_price(i: int) -> int:
	return price_after(cards[i])


## 一张拍品（{leader, price}，cards 里的、view 里的都行）现在再出要出多少：没人领先是 0，有人领先高 1
static func price_after(lot: Dictionary) -> int:
	return 0 if lot.leader < 0 else lot.price + 1


func can_bid(seat: int, i: int, price: int, gold: int, now: float) -> String:
	if i < 0 or i >= cards.size():
		return "invalid"
	if now >= cards[i].ends:
		return "closed"
	if leading(seat) >= 0:
		return "leading"
	if price != next_price(i):
		return "price"
	return "no_gold" if price > maxi(gold, 0) else ""


## 出价（先用 can_bid 查）：离结束不到 extend 秒时顺延到现在之后 extend 秒，不超过整个拍卖的最长。返回被顶掉的座位，没有是 -1
func bid(seat: int, i: int, price: int, now: float) -> int:
	var card: Dictionary = cards[i]
	var beaten: int = card.leader
	card.leader = seat
	card.price = price
	card.ends = maxf(card.ends, minf(now + rules.extend, started + rules.max))
	return beaten


## 是不是 seats 里的座位都领先着一张（没有人还能出价了）
func settled(seats: Array) -> bool:
	return seats.all(func(i): return leading(i) >= 0)


## 马上结束：都定下来
func close(now: float) -> void:
	for c in cards:
		c.ends = minf(c.ends, now)


## 整个拍卖什么时候结束：最晚的那张
func ends() -> float:
	return cards.reduce(func(latest, c): return maxf(latest, c.ends), started)
