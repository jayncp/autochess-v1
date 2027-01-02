class_name VersusBot
extends RunBot
## 多人的人机的新策略（迭代中，docs/plans/bot-heuristic-log.md）。一步一步做：每次 next 看一眼现在的样子，挑这一刻最该做的一件事，
## 时间按真人的账走（BotClock）。牌好不好、怎么站都用纸面的估算（BotSense）比，不试打。
##
## 一回合的先后：选天赋、选牌、用效果牌 → 手牌里有用的上场 → 逛商店（买、升级、刷新，直到不想花了）→ 调装备和站位 → 卖掉没用的 → 准备。
## 时间快不够时（TIDY_TIME）不逛了，直接去调站位。
##
## 牌按原价卖得回来，所以买牌不算花钱，只是占着金币（少吃利息）；真花掉的只有刷新和升级。刷新、升级花完要留下 floor_gold：
## 平时留着吃利息，快死了、到了后期就不留了。

## 性格和打法的参数（以后每个人机由种子抽一组）
const DEFAULTS := {
	"save": 30,  # 平时留多少金币吃利息
	"burst": 99,  # 第几回合起不留了
	"panic": 2.5,  # 照现在这样输，只剩这么几个回合的生命时也不留了
	"tempo": 0,  # 升级比 LEVEL_TURNS 晚几个回合（负的是早）
	"keep": 2,  # 升级花完至少留多少金币
	"rolls": 1,  # 不管留不留钱，每回合至少刷几次（手里还有 REFRESH_GOLD 就刷）
	"price": 0.008,  # 占着 1 金币要换来阵容强多少（相对的）
	"bench": 8,  # 手牌里最多留几张凑合成的
	"picky": 3,  # 选天赋时最多弃几条看盖着的；-1 是不挑，选第一个
	"whim": 0.0,  # 选天赋的偏好：每一类随机加减这么多
	"overbid": 3.0,  # 拍卖出到卡价以上：阵容每强一成，多出几金币
	"likes": -1,  # 偏爱哪一路（BotSense.Taste），-1 是没有
	"fond": 1.4,  # 偏爱的乘多少
	"looks": 0,  # 看不看这回合的对手（0、1）
	"nerve": 20,  # 看到对手比自己强时，少留多少金币
	"camp": 0,  # 卡级：停在这一级刷觉醒，凑到 camp_awake 张、或者到了 camp_until 回合才接着升（0 是不卡）
	"camp_awake": 3,
	"camp_until": 11,
	"camp_left": 10,  # 卡着刷的时候留多少金币
	"hunt": 0,  # 凑觉醒：按还差的那张几次能刷到来算（打算刷这么多次），0 是不算、用 pair
	"pair": 0.1,  # 凑到两张时，合成之后的好处先算几成
	"busy": 18,  # 一回合大约做这么多步就不逛了（第 11 回合起多 BUSY_LATE 步）：步数照真人的量，时间多出来就空着
	"merge": 0.12,  # 合成另加多少好处：空出来的一格以后还能补更好的
	"peek": 3,  # 第 PEEK_TURN 回合起，逛商店之前看几家的阵容（时间够才看）
	"crowd": 0.2,  # 看到一家在用的 4 星以上的牌，买它的好处乘 1 减这么多；有两家在用，手里的对子也不等了
	"assist": 1.0,  # 看重协战几倍（规则试验用）
	"style": 0,  # 1 是每局给座位发一种路线（STYLES），同一桌不重样；顶替 likes、fond
	"bent": 0.0,  # 多想凑这条路线的时机：全队都是这个时机时，阵容多看重几成
	"fog": 0.0,  # 看牌的误差：每局、每个座位对每张牌固定地看高看低，1 约是阵容的 5%
	"tidy": 7,  # 不逛之后最多再调几步站位、装备
	"book": 1,  # 用第几轮学的小表
	"table": 0.0,  # 离线学的小表（单牌站哪、核心搭配）信几成
	"versus": 0.0,  # 对手表（对走腐蚀、靠集结、靠交战的人，哪张好）信几成：换对策卡、买来备着时用
	"reserve": 0,  # 手里最多备几张对策卡：逛完商店看这回合的对手，用得上才换上去
	"answer": 1.0,  # 换对策卡时，克他的那几项多看重几倍
	"stock_up": 0.5,  # 买来备着的好处打几折（再乘上看到几成人走那一路）
	"twin": 1.0,  # 第二张起的协战看重几倍
	"counter": 0.0,  # 看到的人里走腐蚀的越多，越看重抗腐蚀的（庇护、坚固、战前减半）
	"rcores": 0,  # 同 cores，狂暴的
	"rcore_fond": 1.6,
	"cores": 0,  # 手里（场上、手牌）有几张腐蚀的核心就开始往腐蚀凑；0 是不凑
	"core_fond": 1.6,  # 凑的时候腐蚀多看重几倍
	"core_turn": 6,  # 第几回合起才凑
	"scarce": 3.0,  # 避开别人在抢的高星牌：买它的好处乘上（不在别人手里的占几成）的这么多次方
}
## 第几回合起想升到 2、3…7 级（第一个不用）
const LEVEL_TURNS := [0, 0, 2, 4, 6, 9, 12]
## 天赋只看类别（数值还会调）：第 1、2、3 次选到这一类，平均让名次好多少（同样的打法随机选天赋的上万局里量的）
const TALENT_WORTH := {
	"resource": [0.7, 0.45, 0.15], "gamble": [0.6, 0.2, 0.05], "character": [0.4, 0.25, 0.0], "level": [0.3, 0.1, 0.4],
	"equipment": [0.1, 0.3, 0.25], "shop": [0.15, 0.15, 0.1], "interest": [-0.2, 0.0, 0.1], "income": [-0.05, -0.1, -0.1],
	"power": [-0.3, -0.3, -0.2], "awaken": [-0.55, -0.45, -0.2], "race": [-0.75, -0.6, -0.1], "item": [-1.0, -0.35, -0.15],
}
## 几星起的牌才避：低星的一共二十来张、早期人人手里都有，避了白丢强度
const SCARCE_STAR := 4
## 合成空出来的一格，再补一个人大约有原来那张的几成
const FILL := 0.9
## 几成人机喜欢卡在 5 级刷觉醒
const CAMPERS := 0.25
## 后期多做几步；不逛了之后最多再做几步（调站位、收拾），必须做的（选牌、上场、带装备）不受限制
const BUSY_LATE := 3
## 一局里发给座位的路线：[靠哪个时机（0 战前、1 入场、2 交战）, 靠什么（BotSense.Taste）]
const STYLES := [[1, 1], [1, 2], [1, 3], [2, 0], [2, 1], [2, 2], [0, 1], [0, 2], [0, 3], [2, 4]]
## 看牌的误差 1 是阵容的几成
const FOG := 0.05
const PEEK_TURN := 9
## 牌库里剩的不到这么多张，就别等第三张了
const HOPE_LEFT := 3
## 看完别人之后，逛商店的时间至少还要有这么多秒
const PEEK_LEFT := 35.0
## 剩下的时间不够这么多秒就不逛商店了，留给调站位；手慢的要得多，但最多占这一回合的几成
const TIDY_TIME := 10.0
const TIDY_SHARE := 0.3
## 换装备、调站位要强这么多才动手（相对的）：一步、几步的
const WORTH_MOVE := 0.01
const WORTH_TRADE := 0.025

static var _cores := {}

var clock: BotClock
var traits := {}
## 接着要做的几步（一件事要几步的）：[说明, 操作, 参数]
var _queue := []
## 逛完了
var _shopped := false
var _discarded := 0
## 这一回合做了几步
var _steps := 0
## 这一回合开始时能用几秒
var _span := 0.0
## 种子和座位：一局不变的随机偏好用
var _who := 0
var _taste := BotSense.PLAIN
## 看过的人走不走腐蚀：{座位: 是不是}；这回合的对手走不走
var _poison := {}
## 看过的人走哪一路：{座位: Taste}；这回合的对手走哪一路（-1 没看）
var _roads := {}
var _foe_road := -1
## 同上，按对手表的分法
var _sorts := {}
var _foe_sort := ""
## 换对策卡之前场上的牌（换下来的不卖，下回合换回去）；备着的对策卡：{id: true}
var _main := {}
var _stash := {}
var _foe_poison := false
## 没在凑的时候的口味
var _own_taste := BotSense.PLAIN
## 这一局发到的路线（STYLES 的一项），没发是空
var _style := []
## 看到的对手比自己强多少（相对的），没看是 0
var _behind := 0.0
## 看过的人里几家在用：{id: 几家}
var _users := {}


func _init(run: VersusRun, seat: int, changes := {}, slow := 1.0) -> void:
	super(run.seats[seat].state)
	var which: int = changes.get("book", DEFAULTS.book)
	if not _books.has(which):
		_books[which] = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/core/bot_table%s.json" % ("" if which == 1 else str(which))))
	_book = _books[which]
	traits = DEFAULTS.merged(changes, true)
	clock = BotClock.new(run, seat, slow)
	_who = hash([run.config.rng_seed, seat])
	if traits.style > 0:
		var order := range(STYLES.size())
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([run.config.rng_seed, "styles"])
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var held: int = order[i]
			order[i] = order[j]
			order[j] = held
		_style = STYLES[order[seat % order.size()]]
		traits.likes = _style[1]
		if traits.likes == BotSense.Taste.GUARD:
			traits.fond = minf(traits.fond, 1.25)
	if traits.likes >= 0:
		_taste = BotSense.PLAIN.duplicate()
		_taste[traits.likes] = traits.fond
	if traits.assist != 1.0:
		_taste = _taste + [traits.assist]
	if traits.twin != 1.0:
		_taste = _pad(_taste)
		_taste[BotSense.TWIN] = traits.twin
	_own_taste = _taste


## 抽一组性格：由对局的种子和座位定，一局不变
static func draw_traits(seed_value: int, seat: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "traits", seat])
	var likes := rng.randi_range(-1, BotSense.PLAIN.size() - 1)
	var traits_ := {
		"likes": likes,
		"fond": rng.randf_range(1.1, 1.25) if likes == BotSense.Taste.GUARD else rng.randf_range(1.3, 1.7),
		"save": [20, 30, 30, 40][rng.randi_range(0, 3)],
		"tempo": [0, 0, 0, 1][rng.randi_range(0, 3)],
		"rolls": rng.randi_range(1, 2),
		"panic": rng.randf_range(1.5, 3.5),
		"picky": rng.randi_range(1, 3),
		"whim": 0.3,
		"busy": rng.randi_range(15, 21),
	}
	if rng.randf() < CAMPERS:
		traits_.merge({"camp": 5, "hunt": 15, "camp_awake": rng.randi_range(2, 3)})
	return traits_


func begin(field := false) -> void:
	super(field)
	_queue = []
	_shopped = false
	_discarded = 0
	_steps = 0
	_span = clock.left()
	_foe_poison = false
	_foe_road = -1
	_foe_sort = ""
	clock.charge("start")
	if state.talent_offer():
		clock.charge("read_talents")


func pause(rng: RandomNumberGenerator) -> float:
	return clock.pause(rng)


func next() -> bool:
	return clock.has_time() and _act()


## 手里的腐蚀核心够了就往腐蚀凑（卖掉了、不够了就放下）：只乘腐蚀，别的口味照旧
static func _pad(taste: Array) -> Array:
	var out := taste.duplicate()
	while out.size() < 10:
		out.append(1.0)
	return out


## 克某一路的口味：腐蚀怕坚固、庇护、战前减半，集结怕清除技能和狂暴，防守怕狂暴；别的没有是空
func _against(road: int) -> Array:
	var more: float = 1 + traits.answer
	var out := _pad(_taste)
	match road:
		BotSense.Taste.CORRODE:
			out[BotSense.Taste.GUARD] *= more
			out[BotSense.HALVE] *= 1 + 3 * traits.answer
		BotSense.Taste.RALLY:
			out[BotSense.CLEAR] *= more
			out[BotSense.Taste.RAGE] *= 1 + traits.answer * 0.3
		BotSense.Taste.GUARD:
			out[BotSense.Taste.RAGE] *= more
		_:
			return []
	return out


## 这张买来备着值多少：对上看到的人里最怕它的那一路，能强多少，打折
func _hedge(id: String, units: Array) -> float:
	if traits.reserve <= 0 or state.turn < PEEK_TURN or _roads.is_empty() or _stash.size() >= traits.reserve or CardDB.card(id).type != "character":
		return 0.0
	var normal := _taste
	var best := 0.0
	if traits.versus > 0:
		for sort in ["corrode", "rally", "engage"]:
			var often := _sorts.values().count(sort) / float(maxi(_sorts.size(), 1))
			if often > 0:
				_facing = sort
				var base := _worth(units)
				best = maxf(best, (_best_place(units, RunState.new_item(id)).value / base - 1) * often * traits.stock_up)
		_facing = ""
		return best
	for road in [BotSense.Taste.CORRODE, BotSense.Taste.RALLY, BotSense.Taste.GUARD]:
		var share := _roads.values().count(road) / float(_roads.size())
		var tilted := _against(road)
		if share <= 0:
			continue
		_taste = tilted
		var now := _worth(units)
		best = maxf(best, (_best_place(units, RunState.new_item(id)).value / now - 1) * share * traits.stock_up)
		_taste = normal
	return best


## 手里备着的、换下来的：不卖
func _saved(id: String) -> bool:
	return traits.reserve > 0 and (_stash.has(id) or _main.has(id))


func _lean() -> void:
	_lean_route()
	_facing = _foe_sort if traits.versus > 0 and _shopped else ""
	if traits.versus <= 0 and traits.reserve > 0 and _shopped and _foe_road >= 0:
		var tilted := _against(_foe_road)
		if tilted:
			_taste = tilted
	if traits.counter <= 0 or _poison.is_empty():
		return
	var share := _poison.values().count(true) / float(_poison.size())
	if _foe_poison:
		share = 1.0
	if share <= 0:
		return
	_taste = _taste.duplicate()
	while _taste.size() < 8:
		_taste.append(1.0)
	_taste[BotSense.Taste.GUARD] *= 1 + traits.counter * share
	_taste[7] *= 1 + 3 * traits.counter * share


func _lean_route() -> void:
	_taste = _own_taste
	if traits.cores <= 0 and traits.rcores <= 0:
		return
	_taste = _own_taste
	if state.turn < traits.core_turn:
		return
	var found := 0
	var raging := 0
	for item in state.hand + state.lineup_slots:
		if item and CardDB.has(item.get("card", "")):
			found += _core(item.card)
			found += _core(item.equip.card) if item.get("equip", {}) else 0
			raging += _rage_core(item.card)
			raging += _rage_core(item.equip.card) if item.get("equip", {}) else 0
	if traits.rcores > 0 and raging >= traits.rcores and (traits.cores <= 0 or raging > found):
		_taste = _own_taste.duplicate()
		_taste[BotSense.Taste.RAGE] *= traits.rcore_fond
	elif traits.cores > 0 and found >= traits.cores:
		_taste = _own_taste.duplicate()
		_taste[BotSense.Taste.CORRODE] *= traits.core_fond


## 算几张腐蚀的核心：让别的腐蚀更强的（多结算、涨数值），和四星以上自己带腐蚀的角色；觉醒的算两张
static func _core(id: String) -> int:
	if _cores.has(id):
		return _cores[id]
	var c := CardDB.card(id)
	var special: Variant = c.get("special_skills")
	var engine: bool = special is Dictionary and ["extra_resolve", "on_trigger_raise", "on_resolve_bonus", "raise_skills"].any(
		func(k): return special.get(k) is Dictionary and special[k].get("skill") == "corrode" and special[k].get("scope") != "self")
	var big: bool = c.type == "character" and c.star >= 4 and c.get("skills_1") is Dictionary and c.skills_1.has("corrode")
	_cores[id] = (2 if CardDB.is_awakened(id) else 1) if engine or big else 0
	return _cores[id]


## 交战流派的固定核心：让己方多触发一轮交战的（不只自己），交战时给下一位神佑的；觉醒的算两张。中间的位置随便换
static func _rage_core(id: String) -> int:
	var special: Variant = CardDB.card(id).get("special_skills")
	if not special is Dictionary:
		return 0
	var more: bool = special.get("extra_round") is Dictionary and special.extra_round.timing == "on_engage" and special.extra_round.scope != "self"
	var bless: bool = special.get("bless") is Dictionary and "on_engage" in special.bless.get("timings", [])
	return (2 if CardDB.is_awakened(id) else 1) if more or bless else 0


func _act() -> bool:
	_lean()
	if _queue:
		var step: Array = _queue.pop_front()
		return _do(step[0], _op(step[1], step[2]))
	if state.waiting():
		if state.talent_offer():
			return _pick_talent() if traits.picky >= 0 else _resolve_one()
		return _resolve_one() if state.card_offer().is_empty() else _pick_card()
	for i in state.hand.size():
		if _use_item(i):
			return true
	if _strip() or _field():
		return true
	if traits.looks > 0 and clock.looked.is_empty() and clock.glance_foe() >= 0:
		return _look_at(clock.glance_foe())
	if clock.looked.size() < traits.peek and state.turn >= PEEK_TURN and not _shopped and _steps < 8 and clock.left() > PEEK_LEFT * clock.slow and _peek():
		return true
	if not _shopped:
		if _steps < _busy() and clock.left() > minf(TIDY_TIME * clock.slow, _span * TIDY_SHARE) and (_buy() or _level() or _refresh()):
			return true
		_shopped = true
		if traits.reserve > 0:
			_main = {}
			for item in state.lineup_slots:
				if item:
					_main[item.card] = true
					if item.equip:
						_main[item.equip.card] = true
			for id in _stash.keys():  # 卖掉了的、成了主力的不算备着
				if _main.has(id) or state.owned(id) == 0:
					_stash.erase(id)
			return _act()
	return _steps < _busy() + traits.tidy and _arrange() or _clear_hand()


## 做到第几步就不逛了
func _busy() -> int:
	return traits.busy + (BUSY_LATE if state.turn > 10 else 0)


# ---- 阵容的估算 ----

## 场上的角色，从前往后：[{at: 第几格, item, team: 全队加成给它的标签, unit: BotSense.unit}]
func _units() -> Array:
	var team := TeamBonus.tags(state)
	var out := []
	for i in state.slots():
		var item: Dictionary = state.lineup_slots[i]
		if item:
			out.append({"at": i, "item": item, "team": team.get(i, []), "unit": _look(item, item.equip, team.get(i, []))})
	return out


## 角色 item 带着装备 equip（一项，没有是 {}）的样子
func _look(item: Dictionary, equip: Dictionary, team := []) -> Dictionary:
	return BotSense.unit(item.card, equip.get("card", ""), item.tags + team, equip.get("tags", []))


func _worth(units: Array) -> float:
	return _value(units.map(func(u): return u.unit))


## 按自己的口味估
func _value(units: Array) -> float:
	var value := BotSense.worth(units, _taste) * _leaning(units)
	if traits.table <= 0 and (traits.versus <= 0 or _facing == ""):
		return value
	return value * exp(clampf(_booked(units), -3.0, 3.0) / _book.scale)


## 按发到的路线、看牌的误差多看重几倍
func _leaning(units: Array) -> float:
	if units.is_empty() or traits.fog <= 0 and (traits.bent <= 0 or _style.is_empty()):
		return 1.0
	var more := 0.0
	if traits.bent > 0 and _style:
		more += traits.bent * units.filter(func(u): return u.when[_style[0]]).size() / float(units.size())
	if traits.fog > 0:
		for u in units:
			more += FOG * traits.fog * (_blur(u.card) + (_blur(u.equip) if u.equip else 0.0))
	return exp(clampf(more, -6.0, 6.0))


## 对一张牌固定看高看低多少（大约是标准正态）
func _blur(id: String) -> float:
	var key := CardDB.base_id(id)
	if not _blurs.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([_who, "blur", key])
		_blurs[key] = clampf(rng.randfn(), -2.5, 2.5)
	return _blurs[key]


var _blurs := {}
const SPOT := [0, 1, 1, 2, 2, 3, 3]
static var _books := {}
var _book := {}
## 正照着哪种对手估："" 是一般的
var _facing := ""


## 小表上这套阵容加减多少（胜率的对数几率）
func _booked(units: Array) -> float:
	var total := 0.0
	var n := units.size()
	var ids := []
	for u in units:
		ids.append([CardDB.base_id(u.card), CardDB.base_id(u.equip) if u.equip else ""])
	var foe: Dictionary = _book.versus.get(_facing, {}) if _facing else {}
	for i in n:
		var spot: int = SPOT[i]
		for id in ids[i]:
			if id == "" or not _book.cards.has(id):
				continue
			if traits.table > 0:
				total += traits.table * _book.cards[id][spot]
			if foe:
				total += traits.versus * foe[id][spot]
		if traits.table > 0 and CardDB.is_awakened(units[i].card):
			total += traits.table * _book.awake.get(ids[i][0], 0.0)
	if traits.table > 0:
		for core in _book.pairs:
			var at := -1
			for i in n:
				if core in ids[i]:
					at = i
					break
			if at < 0:
				continue
			var mates: Dictionary = _book.pairs[core]
			for i in n:
				for id in ids[i]:
					if id != core and mates.has(id):
						total += traits.table * mates[id][1 if i > at else 0]
	return total


## 一套别人的阵容是哪种对手
static func _sort(units: Array) -> String:
	if BotSense.route(units) == BotSense.Taste.CORRODE:
		return "corrode"
	return "engage" if units.filter(func(u): return u.when[2]).size() * 2 > units.size() else "rally"


## 把第 k 个换成 unit 之后值多少
func _worth_with(units: Array, k: int, unit: Dictionary) -> float:
	var list := units.map(func(u): return u.unit)
	list[k] = unit
	return _value(list)


## 一张角色（一项）上场最多让阵容值多少：{value, at: 放到哪一格, drop: 换下来的角色的 id（空位是 ""）}。换下来的人的装备留给它
## （规则上他带着装备一起回手牌，由 _strip 拆下来，再重新给）
func _best_place(units: Array, item: Dictionary) -> Dictionary:
	var empty := state.first_empty_slot()
	if empty >= 0:
		var bare := _look(item, item.equip)
		var list := units.map(func(u): return u.unit)
		var best := 0.0
		for k in [0, list.size() / 2, list.size()]:  # 站位以后还会调，按放得好的算
			var trial := list.duplicate()
			trial.insert(k, bare)
			best = maxf(best, _value(trial))
		return {"value": best, "at": empty, "drop": ""}
	var found := {"value": 0.0, "at": -1, "drop": ""}
	for k in units.size():
		var value := _worth_with(units, k, _look(item, item.equip if item.equip else units[k].item.equip, units[k].team))
		if value > found.value:
			found = {"value": value, "at": units[k].at, "drop": units[k].item.card}
	return found


## 一件装备（一项）给谁最好：{value, at, drop: 换下来的装备的 id}
func _best_host(units: Array, equip: Dictionary) -> Dictionary:
	var found := {"value": 0.0, "at": -1, "drop": ""}
	for k in units.size():
		var value := _worth_with(units, k, _look(units[k].item, equip, units[k].team))
		if value > found.value:
			found = {"value": value, "at": units[k].at, "drop": RunState.equip_id(units[k].item)}
	return found


## 再拿到一张 id 有多好：{gain: 阵容强多少（相对的）, at: 放到场上哪一格（-1 放手牌）, cost: 卖掉换下来的之后占几金币}
func appraise(id: String, price: int) -> Dictionary:
	var units := _units()
	var now := _worth(units)
	var item := RunState.new_item(id)
	if CardDB.card(id).type == "equipment":
		var host := _best_host(units, item)
		if host.at < 0:
			return {"gain": 0.0, "at": -1, "cost": price}
		return {"gain": host.value / now - 1, "at": host.at, "cost": price - (state.sell_price(host.drop) if host.drop else 0)}
	var copies := _plain(id)
	if copies == 2:
		return {"gain": _merged(units, id) / now - 1 + traits.merge, "at": -1, "cost": price}
	var place := _best_place(units, item)
	var gain: float = place.value / now - 1
	var out := {"gain": gain, "at": place.at, "cost": price - (state.sell_price(place.drop) if place.drop else 0)}
	if copies == 1 and _bench().size() < traits.bench and not _hopeless(id):  # 凑成一对：上不了场也可以先留着
		var hope: float = (_merged(units, id) / now - 1) * (_chance(id) if traits.hunt else traits.pair)
		if hope > maxf(gain, 0):
			return {"gain": hope, "at": -1, "cost": price}
		out.gain += hope
	return out


## 再刷 hunt 次，刷到一张 id 的机会：看这个等级出这个星级的概率、牌库里还剩几张（牌面上都写着）
func _chance(id: String) -> float:
	var star: int = CardDB.card(id).star
	var all := 0
	for other in state.config.cards:
		if CardDB.card(other).type == "character" and CardDB.card(other).star == star:
			all += state.stock(other)
	if all == 0:
		return 0.0
	var once: float = state.shop_odds()[star - 1] * state.stock(id) / all
	return 1 - pow(1 - once, state.config.economy.shop.character * traits.hunt)


## 合成觉醒的之后阵容值多少：场上有一张就原地变，没有就按最好的放法
func _merged(units: Array, id: String) -> float:
	var awake := CardDB.awakened_id(id)
	if awake == "":
		return 0.0
	var held := units.filter(func(u): return u.item.card == id)
	if held.is_empty():
		return _best_place(units, RunState.new_item(awake)).value
	var list := []
	for u in units:
		if u == held[0]:
			list.append(BotSense.unit(awake, RunState.equip_id(u.item), u.item.tags + u.team, u.item.equip.get("tags", [])))
		elif not u in held:
			list.append(u.unit)
	if held.size() < 2:
		return _value(list)
	# 两张都在场上：合成空出一格，另一张的装备退回来给补上的人。补手牌里最好的；没有就当补上差一点的（同样的再来一张，打个折）
	var at := units.find(held[1])
	var gear: Dictionary = held[1].item.equip
	var fill := list.duplicate()
	fill.insert(at, BotSense.unit(id, gear.get("card", ""), [], gear.get("tags", [])))
	var best := lerpf(_value(list), _value(fill), FILL)
	for item in _bench():
		if item.card != id:
			fill[at] = _look(item, item.equip if item.equip else gear)
			best = maxf(best, _value(fill))
	return best


## 普通的（没觉醒的）有几张
func _plain(id: String) -> int:
	return (state.hand + state.lineup_slots).filter(func(item): return item.get("card", "") == id).size()


## 手牌里的角色
func _bench() -> Array:
	return state.hand.filter(func(item): return _is(item, "character"))


static func _is(item: Dictionary, type: String) -> bool:
	return CardDB.has(item.get("card", "")) and CardDB.card(item.card).type == type


# ---- 上场 ----

## 手牌里的角色带着装备（刚换下来的）：用不上的卖掉，留着的拆开，装备好给别人
func _strip() -> bool:
	for i in state.hand.size():
		var item: Dictionary = state.hand[i]
		if _is(item, "character") and item.equip:
			if _junk(item) and state.can_sell([RunState.HAND, i]) == "":
				return _do("卖 %s" % CardDB.card_name(item.card), _op("sell", [[RunState.HAND, i]]))
			return _do("拆下装备", _op("split", [i]))
	return false


## 带着成长装备
static func _growing(item: Dictionary) -> bool:
	return item.equip and _grows(item.equip.card)


## 手牌里能让阵容变强的角色、装备放上去：挑好处最大的一张
func _field() -> bool:
	var units := _units()
	var now := _worth(units)
	var best := {}
	for i in state.hand.size():
		var item: Dictionary = state.hand[i]
		var place := {}
		if _is(item, "character"):
			place = _best_place(units, item)
		elif _is(item, "equipment"):
			if _grows(item.card):  # 成长装备纸面上看不出来，照 RunBot 的给法
				var host := grow_host()
				place = {"value": now * 1.5 if host >= 0 else 0.0, "at": host}
			else:
				place = _best_host(units, item)
				if place.at >= 0 and _growing(state.lineup_slots[place.at]):
					continue
		else:
			continue
		if place.at >= 0 and place.value > now * (1 + WORTH_MOVE) and place.value > best.get("value", 0.0):
			best = place.merged({"hand": i})
	return best and _do("上场 %s" % CardDB.card_name(state.hand[best.hand].card), _op("drop", [[RunState.HAND, best.hand], [RunState.LINEUP, best.at]]))


# ---- 看别人 ----

## 看一眼这回合的对手（花时间），拿同样的眼光比一比谁强
func _look_at(seat: int) -> bool:
	var foe: Array = clock.look(seat).lineup
	_foe_poison = BotSense.route(foe.map(func(u): return BotSense.unit(u[0], u[1], u[2], u[3]))) == BotSense.Taste.CORRODE
	_poison[seat] = _foe_poison
	_foe_road = BotSense.route(foe.map(func(u): return BotSense.unit(u[0], u[1], u[2], u[3])))
	_foe_sort = _sort(foe.map(func(u): return BotSense.unit(u[0], u[1], u[2], u[3])))
	_sorts[seat] = _foe_sort
	_roads[seat] = _foe_road
	var theirs := BotSense.worth(foe.map(func(u): return BotSense.unit(u[0], u[1], u[2], u[3])))
	_behind = theirs / _worth(_units()) - 1
	if on_step.is_valid():
		on_step.call("看对手，比自己强 %d%%" % roundi(_behind * 100), RunState.Outcome.new(""))
	return true


## 看一家还没看过的：先看生命多的，他们活得久、抢得久
func _peek() -> bool:
	var best := -1
	for life in clock.lives():
		if not life[0] in clock.looked and (best < 0 or life[1] > clock.life_of(best)):
			best = life[0]
	if best < 0:
		return false
	var mine := {}
	var seen: Array = clock.look(best).lineup
	_poison[best] = BotSense.route(seen.map(func(u): return BotSense.unit(u[0], u[1], u[2], u[3]))) == BotSense.Taste.CORRODE
	_sorts[best] = _sort(seen.map(func(u): return BotSense.unit(u[0], u[1], u[2], u[3])))
	_roads[best] = BotSense.route(seen.map(func(u): return BotSense.unit(u[0], u[1], u[2], u[3])))
	for u in seen:
		for id in [u[0], u[1]]:
			if id:
				mine[CardDB.base_id(id)] = true
	for id in mine:
		_users[id] = _users.get(id, 0) + 1
	if on_step.is_valid():
		on_step.call("看一家的阵容", RunState.Outcome.new(""))
	return true


# ---- 花钱 ----

## 商店里最划算的一张
func _buy() -> bool:
	var best := {}
	for slot in state.shop.size():
		if state.shop[slot] == "" or state.can_buy(slot) != "":
			continue
		var look := appraise(state.shop[slot], state.buy_cost(state.shop[slot]))
		var gain: float = look.gain
		var id: String = state.shop[slot]
		if CardDB.card(id).star >= SCARCE_STAR and not (CardDB.card(id).type == "character" and _plain(id) == 2):
			gain *= pow(_free(id), traits.scarce) * pow(1 - traits.crowd, _users.get(id, 0))
		if traits.reserve > 0:
			var hedge := _hedge(id, _units())
			if hedge > gain and not _stash.has(id):
				gain = hedge
				look = {"gain": hedge, "at": -1, "cost": state.buy_cost(id), "hedge": true}
		var score: float = gain - traits.price * maxf(look.cost, 0.0)
		if score > best.get("score", 0.0):
			best = look.merged({"score": score, "slot": slot})
	if best.is_empty():
		return false
	if best.has("hedge"):
		_stash[state.shop[best.slot]] = true
	var to := [RunState.LINEUP, best.at] if best.at >= 0 else [RunState.HAND, state.hand.size()]
	return _do("买 %s" % CardDB.card_name(state.shop[best.slot]), _op("drop", [[RunState.SHOP, best.slot], to]))


## 这张牌不在别人手里的占几成：牌面上写着一共几张、牌库里还剩几张、自己有几张
func _free(id: String) -> float:
	var mine := state.owned(id) + state.shop.count(id)
	return clampf(float(state.stock(id)) / maxi(state.total_copies(id) - mine, 1), 0.0, 1.0)


## 这张凑第三张没指望了：牌库里剩得太少，或者看到好几家在用
func _hopeless(id: String) -> bool:
	return CardDB.card(id).star >= SCARCE_STAR and (state.stock(id) < HOPE_LEFT or _users.get(id, 0) >= 2)


## 刷新、升级花完至少留这么多金币
func floor_gold() -> int:
	var loss := state.turn + 6.0  # 输一场大约扣多少
	if state.turn >= traits.burst or state.life <= loss * traits.panic:
		return 0
	if _camping():
		return traits.camp_left
	return maxi(traits.save - (traits.nerve if _behind > 0 else 0), 0)


## 正卡在这一级刷觉醒
func _camping() -> bool:
	return traits.camp > 0 and state.level == traits.camp and state.turn < traits.camp_until \
		and state.lineup_slots.filter(func(item): return CardDB.is_awakened(item.get("card", ""))).size() < traits.camp_awake


func _level() -> bool:
	if _camping():
		return false
	if state.level >= LEVEL_TURNS.size() or state.turn < LEVEL_TURNS[state.level] + traits.tempo or state.can_buy_level() != "":
		return false
	return state.gold - state.level_cost() >= traits.keep and _do("升级", _op("buy_level"))


func _refresh() -> bool:
	var least := REFRESH_GOLD if _rolls < traits.rolls else floor_gold() + state.refresh_cost()
	if state.gold < least or state.can_refresh() != "":
		return false
	_rolls += 1
	return _do("刷新", _op("refresh"))


# ---- 收拾 ----

## 装备换人、两个人换位置：挑好处最大的一样。装备互换要几步，排进 _queue
func _arrange() -> bool:
	var units := _units()
	var now := _worth(units)
	var list := units.map(func(u): return u.unit)
	var best := now * (1 + WORTH_MOVE)
	var pick := []
	for i in units.size():
		for j in range(i + 1, units.size()):
			var trial := list.duplicate()
			trial[i] = list[j]
			trial[j] = list[i]
			var value := _value(trial)
			if value > best:
				best = value
				pick = ["swap", i, j]
			var a: Dictionary = units[i].item
			var b: Dictionary = units[j].item
			if a.equip.is_empty() and b.equip.is_empty() or _growing(a) or _growing(b):
				continue
			trial = list.duplicate()
			trial[i] = _look(a, b.equip, units[i].team)
			trial[j] = _look(b, a.equip, units[j].team)
			value = _value(trial)
			if value - now * WORTH_TRADE > best - now * WORTH_MOVE:
				best = value
				pick = ["trade", i, j]
	if pick.is_empty():
		return false
	var at: int = units[pick[1]].at
	var to: int = units[pick[2]].at
	if pick[0] == "swap":
		return _do("换位置", _op("drop", [[RunState.LINEUP, at], [RunState.LINEUP, to]]))
	if units[pick[1]].item.equip.is_empty():
		var held := at
		at = to
		to = held
	# 卸下 at 的，装到 to 身上，换下来的那件（在手牌里同一个位置）再给 at
	var swap_back: bool = not state.lineup_slots[to].equip.is_empty()
	var hand := state.hand.size()
	_queue = [["换装备", "drop", [[RunState.HAND, hand], [RunState.LINEUP, to]]]]
	if swap_back:
		_queue.append(["换装备", "drop", [[RunState.HAND, hand], [RunState.LINEUP, at]]])
	return _do("卸下装备", _op("unequip", [at]))


## 卖掉手牌里用不上的：凑不成对的角色、没人要的装备
func _clear_hand() -> bool:
	for i in range(state.hand.size() - 1, -1, -1):
		var item: Dictionary = state.hand[i]
		if _junk(item) and state.can_sell([RunState.HAND, i]) == "":
			return _do("卖 %s" % CardDB.card_name(item.card), _op("sell", [[RunState.HAND, i]]))
	return false


## 手牌里的这张用不上：能上场的都上过了，所以装备、觉醒的、凑不成对的角色都是
func _junk(item: Dictionary) -> bool:
	if _saved(item.card):
		return false
	if _is(item, "equipment"):
		return not _grows(item.card)
	return _is(item, "character") and (CardDB.is_awakened(item.card) or _plain(item.card) < 2 or _hopeless(item.card))


# ---- 选 ----

## 天赋：弃掉不是最好的、下面还盖着牌的，看看盖着的是什么（只花时间），都看过了选最好的
func _pick_talent() -> bool:
	var offer := state.talent_offer()
	var best := -1
	for p in offer.slots.size():
		if offer.slots[p] and (best < 0 or _talent_worth(offer, p) > _talent_worth(offer, best)):
			best = p
	if _discarded < traits.picky:
		for p in offer.slots.size():
			if p != best and offer.slots[p].size() > 1 and state.can_discard_talent(p) == "":
				_discarded += 1
				return _do("弃天赋 %s" % TalentDB.desc(offer.slots[p][0]), _op("discard_talent", [p]))
	return _do("选天赋 %s" % TalentDB.desc(offer.slots[best][0]), _op("choose_talent", [best]))


func _talent_worth(offer: Dictionary, p: int) -> float:
	var category: String = TalentDB.talent(offer.slots[p][0]).category
	var whim: float = (hash([_who, category]) % 1000 / 500.0 - 1) * traits.whim
	return TALENT_WORTH.get(category, [0.0, 0.0, 0.0])[clampi(offer.stage, 1, 3) - 1] + whim


## 待选的牌：选让阵容最强的
func _pick_card() -> bool:
	var cards: Array = state.card_offer().cards
	var best := 0
	var top := -INF
	for k in cards.size():
		var gain: float = appraise(cards[k], 0).gain if CardDB.has(cards[k]) else 0.0
		if gain > top:
			top = gain
			best = k
	return _do("选 %s" % CardDB.card_name(cards[best]), _op("choose_card", [best]))


## 拍卖：付得起的里面好处最大的。卡价以内的钱卖得回来，超过的真花掉了，按好处的大小给（overbid）
func pick_bid(cards: Array, _taste := 0) -> Array:
	var best := []
	var top := 0.0
	for i in cards.size():
		var c: Dictionary = cards[i]
		if c.open and (c.price == 0 or c.price <= state.gold):
			var gain: float = appraise(c.card, c.price).gain
			var score: float = gain - traits.price * c.price
			if score > top and c.price <= CardDB.card(c.card).star + gain * 10 * traits.overbid:
				top = score
				best = [i, c.price]
	return best


func _op(op: String, args := []) -> RunState.Outcome:
	var out := super(op, args)
	if out.ok():
		clock.charge(op)
		_steps += 1
	return out
