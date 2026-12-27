## 多人的两个命令（versus_demo、versus_stats）和测试共用的（preload 进来用，不是一个命令）：假的战斗时长、全桌的牌一张不多一张不少

## 假的时长：1 倍速下一个事件平均多少秒（战斗场景的测量模式量过人机打的 15 局、约 970 场：各个回合段都在 0.79–0.84，只求大致对）
const SECONDS_PER_EVENT := 0.82


## 一场回放 1 倍速大约多少秒：按事件数算，不碰战斗场景
static func fake_seconds(sim: Dictionary) -> float:
	return sim.events.size() * SECONDS_PER_EVENT


## 走到下一件到点的事（换阶段、冻结、人机的一步）刚过，返回发生了什么；多走一点点是免得小数的误差停在前面
static func step(run: VersusRun) -> Array:
	return run.advance(maxf(run._outside, 0.0) + maxf(run.next_at() - run.time, 0.0) + 1e-6)


## 全桌的牌对不对："" 是对，否则写哪一种多了少了。牌库（可以是负数）+ 这一局移除的 + 拍卖台上还没发的 + 每个座位的商店、手牌、
## 场上（连同装备）、待选的牌 = 开局的总数；觉醒的按 3 张，衍生卡、效果牌不算
static func count_problem(run: VersusRun) -> String:
	var count := run.pool.counts.duplicate()
	for id in run.pool.removed:
		count[id] = count.get(id, 0) + run.pool.removed[id]
	var ids := []
	if run.auction and run.phase == VersusRun.AUCTION:
		ids.append_array(run.auction.cards.map(func(c): return c.card))
	for seat in run.seats:
		ids.append_array(seat.state.shop)
		for item in seat.state.hand + seat.state.lineup_slots:
			ids.append_array([item.get("card", ""), RunState.equip_id(item)])
		for offer in seat.state.pending_cards:
			ids.append_array(offer.cards)
	for id in ids:
		if CardDB.has(id) and not CardDB.is_derived(id):
			var base := CardDB.base_id(id)
			count[base] = count.get(base, 0) + (RunState.AWAKENED_COPIES if CardDB.is_awakened(id) else 1)
	var full := run.config.full_pool()
	for id in count.keys() + full.keys():
		if count.get(id, 0) != full.get(id, 0):
			return "第 %d 回合 %s：%s 一共 %d 张，应为 %d" % [run.turn, run.phase, id, count.get(id, 0), full.get(id, 0)]
	return ""
