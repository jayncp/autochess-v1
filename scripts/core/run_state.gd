class_name RunState
extends RefCounted
## 对局状态（docs/plans/run-state.md）：一局里"备战"那一半的状态和规则：金币、经验、等级、牌库、商店、手牌、队列、待选的天赋和牌、生命。
## 纯逻辑，不依赖场景；界面只读它、向它发操作，不直接改里面的数组。规则见 docs/design/economy.md。
##
## 操作（refresh、buy、buy_level、sell、drop……）先检查能不能做：不能做什么都不改，返回的 Outcome 带原因；
## 能做就改状态，Outcome 带"发生了什么"的列表。查询（can_*、*_cost、interest……）不改状态；
## 界面显示的数、能不能的判断、实际扣的钱问的是同一个函数，改数的条目（3.7）只在 stat、weight 里算。
## 摆阵的每种拖放都是 drop(从哪, 到哪)（docs/plans/run-state.md 3.3 的表）；以后卡包、天赋、事件给牌、收牌、
## 换牌走 gain、lose、replace 这三个入口（3.8），买、卖也走它们里面的同一套。手里的牌变多之后都检查三张合成。
##
## 一张牌（docs/plans/card-tags.md 第 4 节）：手牌和队列里的一项是字典。角色是 {card, tags, equip}，equip 是装着的那件装备，
## 自己也是一项 {card, tags}，没带装备是 {}；单独的装备、效果牌是 {card, tags}。tags 是跟着这张牌走的加成的标签（CardTags）。
## 搬动时整项搬，装备带着自己的标签走（new_item 生成一张新的，equip_id 取装备的 id）。觉醒的牌存的就是 xxx_awakened 这个 id。
## 效果牌（ItemDB：卡包、快速升级、清仓、对着目标用的；docs/plans/adventure-logic.md 3.6、target-items.md）也是手牌里的一项
## {card: 效果牌 id, tags: []}：只能待在手牌里挪顺序，不能上场、不能当装备、不参与合成，整理手牌时排在最后；可以卖出（丢掉：得 0 金币，
## 不算卖出价格的加成，不回牌库，清仓不管它）；use 用掉它，
## 对着目标用的（kind 是 target）多给一个目标的位置（targets 列出能用的），做什么在 TalentEngine 的"对着一张牌做"里。
## 位置写成 [区域, 下标]，区域是 HAND、LINEUP、SHOP。放进手牌时下标是放好之后的位置，超出范围就放在末尾。
## 待选的牌最上面那项的第 i 张拖到场上、手牌里时（choose_card 带 to），它的位置是 [PENDING, i]（只出现在 equip 这件事的 from 里）。
## 角色身上装着的装备的位置写成 [区域, 下标, EQUIP]（效果牌的目标、原地换）。
##
## 待选的东西（docs/plans/talent-popup.md 第 2、3 节、docs/plans/events.md）：等玩家决定的事，分三样存，互不影响：
## - 待选的天赋 pending_talents：排队，先来的先选（单人里同一时间最多一个）。3 个位置，每个位置上面一张明的、下面盖着的；
##   discard_talent 删掉最上面那张，choose_talent 选最上面那张。没选时别的操作照常（商店也能用），只是不能选对手、开战；
## - 待选的牌 pending_cards：后来的在上面，先选最上面的（choose_card）。两种：pack 打开了的卡包摆出来的几张，
##   pick 天赋给的"从几张里选 1 张"（拿 gain 张）。没选完时商店用不了（刷新、买、锁定），摆阵、卖、升级、用效果牌照常。
##   第三种：swap 置换（效果牌对着一个角色用了之后摆出的几张同星级的，选中的原地换掉它；事件"变化"也是它，item 是事件的 id）。
##   被置换的那一项（角色身上的装备也行）带着 SWAPPING 的标记，搬动照常（标记跟着走），不能卖、不参与合成，选完去掉标记。
##   第四种：event 事件给的"几张里选 1 张"（熔炼）；
##   选的时候可以直接放到场上、手牌里的某处（choose_card 的 to，同从商店拖）：置换的不行；正好凑够三张合成的只算选中，照常进手牌末尾；
##   天赋给的"获得 N 张"放下的是一张，其余进手牌末尾；
## - 待处理的事件 pending_events：排队，第一项是现在的：{offer: 摆出的两个事件,
##   event: 选了哪个（没选是 ""）, steps: 办了几步}。两个里必须选一个（choose_event）；选了之后一步一步办（event_step：选项、目标），
##   办够了（事件的 steps）自动办完；skip_event 是放弃（一步都没办，能放弃的才行）或停下（办过一步之后）。办完、放弃之后这一项去掉，
##   记进 event_log。没处理完时别的操作照常（商店也能用），只是不能选对手、开战。事件的定义在设定里（RunConfig.events），效果在 TalentEngine。
## 摆出来的牌、天赋算已经从牌库、天赋池拿出，没选的放回。三样都会挡住选对手、开战（waiting 给原因，天赋、事件、牌的先后）。
## 生命（life、max_life）的上限和每次扣多少由流程（AdventureRun）给，打完一场之后的事在 after_battle 里。
## 玩家的操作（PLAYER_OPS）做成之后调 on_op（可以不给）：冒险模式的对局记录经 AdventureRun 接在这里，这里不认识记录。
##
## 天赋（3.9，定义和写法的校验在 TalentDB，效果在 TalentEngine）：每个玩家一个天赋池；流程在天赋的回合调 offer_talents
## 摆出 6 张。这里只存天赋的状态（talents、talent_pool、talent_order），效果都在 TalentEngine：每个操作做完之后，
## 天赋看这个操作"发生了什么"（_finish → TalentEngine.react），该触发的做掉，做出来的事也接着看。
## 一直生效的（改数的条目、金币的下限、不能做的操作、全队的加成有哪几条）不存档，由 TalentEngine.rebuild 从选了的天赋现算：
## 选了天赋、读档、进入回合时重算。全队的加成给场上每张牌的标签按现在的阵容现算（tags_at、lineup，docs/plans/card-tags.md 第 5 节），
## 换了站位、上下场、合成之后马上跟着变；手牌里的牌只有自己的标签。
##
## 原因（Outcome.reason）：
## - no_gold：金币不够（花完会低于金币的下限）
## - blocked：这个操作现在不能做（在 blocked 里）
## - max_level：已经满级（快速升级：超过了能用的等级）
## - empty：这个位置没有牌；没有待选的牌、天赋
## - unknown：效果牌或认不出的牌（只能在手牌里挪顺序），或者不是卡牌的 id
## - pending_talent：有天赋没选（不能选对手、开战）
## - pending_event：有事件没处理完（不能选对手、开战）
## - pending_cards：有待选的牌没选完（商店用不了；不能选对手、开战）；事件的这一步摆出来的牌没选（不能办下一步）
## - full：生命满了（事件的"恢复 1 点生命"）
## - no_cards：卡包的条件在牌库里一张都抽不出（牌不消耗）；天赋池里没有这一次能出的
## - no_units：场上没有角色（清仓）
## - last：天赋只剩 1 张，不能删
## - unavailable：调试控制台拿不到这条天赋（已经有了、正摆着、这一局删掉了；指定下一次天赋：已经有了、删掉了）
## - same：已经是这样了（放回原处）
## - locked_slot：卡位没解锁
## - no_slot：没有空卡位（双击上场时 first_empty_slot() 是 -1）
## - no_target：装备要放在角色身上；对着目标用的效果牌一个能用的目标都没有
## - no_equip：没有装备可以拆、可以卸下
## - wrong_type：原地换时角色只能换成角色、装备换成装备
## - invalid：不能这样放（比如放到商店）；效果牌不能对这张牌用
##
## 发生了什么（Outcome.events，每件事一个字典，type 是种类；card 是卡牌 id（认不出的牌是 ""），位置是 [区域, 下标]）：
## - round {turn}：进入一个回合
## - interest {gold}：利息（按上一回合结束时的金币）
## - income {gold}：每回合的金币
## - xp {amount}：每回合的经验
## - level_up {level, source, cost}：升到几级；source 是 xp（经验够了自动升）、buy（买的，cost 是花了多少）、item（快速升级）
## - free_refreshes {count}：得到几次免费刷新
## - refresh {source, cost, shop}：商店换了一批；source 是 auto（进入回合）、manual（花钱）、free（用了免费次数）、
##   talent（天赋刷的）
## - lock {locked}：锁定、解锁商店
## - buy {slot, card, cost}：买了商店第 slot 格
## - sell {card, from, price}：卖了一张牌（效果牌的 price 是 0，card 是效果牌的 id；以后"卖出时"的天赋不算它）
## - gain {card, to}：得到一张牌（买来的、给的），放在 to
## - lose {card, from, to}：失去一张牌，to 是去向（CardPool.RETURN 回牌库、CardPool.REMOVE 这一局移除）
## - unequip {card, from, to}：装备离开角色，变成手牌里的一张
## - move {card, from, to}：自己的牌换了位置（上场、替换、移动、互换、回手牌、调整顺序；替换、互换是两条）
## - equip {card, from, at}：装备放到 at 的角色身上（从手牌或商店）
## - replace {at, old, card}：原地换了一张牌（位置和装备不变）
## - awaken {card, at, from}：三张合成了觉醒的 card，落在 at；from 是另外两张合成前的位置（空出来了）
## - sort：整理了手牌
## - use {card, from, cards, at}：用掉手牌 from 的效果牌 card；卡包是打开，cards 是摆出来的几张（放在待选的牌的最上面），
##   对着目标用的 at 是目标（去掉这张效果牌之后的位置），别的效果牌没有这两项；之后是它做的事（升级、卖出、复制的 gain、
##   变掉的 replace、打标签的 tag、置换摆出来的 offer）
## - choose {kind, index, card, item | talent | event}：选了待选的第 index 个。卡包（pack）：item 是哪个卡包，card 是选中的牌，
##   之后是它的 gain（放到场上、手牌里某处时同从商店拖：gain，装备是 gain 和 equip，被换下的 move、unequip），其余放回牌库；天赋给的（pick）：talent 是哪条天赋，之后是 gain（几张）；置换（swap）：item 是哪张效果牌
##   （或哪个事件），之后是被置换的那张的 replace；事件给的（event）：event 是哪个事件，之后是 gain；
##   天赋（talent）：talent 是选中的天赋，之后是它的 talent 和拿到时的效果，其余放回天赋池；
##   事件（kind 是 event、没有 card）：event 是选中的事件，之后是选定时做的事（魔鬼交易的代价和奖励），不用办的接着是 event_end
## - event_step {event, option, at, cost}：事件办了一步：第 option 个选项，at 是目标的位置（几个），cost 花了多少；之后是它做的事，
##   办够了接着是 event_end
## - event_end {event, end}：事件处理完了：done 办过（哪怕只办了一步；不用办的选了就是）、skip 一步都没办就放弃了
## - offer {kind, …}：来了一项待选的。天赋 {kind: talent, stage, quality, slots}（排进待选的天赋；slots 每个位置 [明的, 盖着的]，
##   界面只能给玩家看明的）；天赋给的 {kind: pick, talent, cards}、置换 {kind: swap, item, at, cards}、事件给的 {kind: event, event, cards}
##   （放在待选的牌的最上面）；事件 {kind: event, events}（排进待处理的事件）
## - discard {index, talent, next}：删掉第 index 个位置最上面的天赋（这一局移除），next 是露出来的那张（没有是 ""）
## - talent {talent, from}：拿到一条天赋（from 是给它的那条天赋，自己选的是 ""）
## - trigger {talent, effect}：一条天赋的第 effect 条效果触发了（拿到时立刻做的不记），之后是它做的事
## - gold {gold}：天赋给的（或拿走的）金币；调试控制台加的金币（debug_gold）
## - take {slot, card}：天赋从商店拿走第 slot 格（不花钱），之后是 gain
## - talent_quality {stage, quality}：第 stage 次天赋的品质改了
## - result {result}：打完一场，win、draw、loss
## - fortune {gold}：财富的金币
## - life {change, life, max_life}：生命变了多少、变成几点；上限变了时带 max_life（变成几点）
## - tag {at, card, tag}：天赋给场上 at 的牌打上一条标签（存在牌上，"每回合开始时永久 +1"这种）；效果牌打上的标签；
##   每回合开始时场上带着成长装备（CardDB.GROW）的角色加的战斗力

const VERSION := 7
const MAX_LEVEL := 7
## 队列固定 7 格，按等级解锁前几格
const LINEUP_SIZE := 7
## 一张觉醒的牌按几张原卡算（牌库、卖出）
const AWAKENED_COPIES := 3
const HAND := "hand"
const LINEUP := "lineup"
const SHOP := "shop"
## 待选的牌（最上面那项）里的一张：拖到场上、手牌里时的来处（见文件开头）
const PENDING := "pending"
## 位置的第三项：那个角色身上装着的装备
const EQUIP := "equip"
## 被置换、等着选的那一项身上的标记（见文件开头）
const SWAPPING := "swapping"
## 改数的条目能改的数（3.7）：
## - 花费（取整后不低于 0，几个固定值取小的）：COSTS；
## - 收入和别的整数（几个固定值取大的）：sell_price、round_gold、round_xp、interest、interest_cap、slots，
##   round_free_refreshes（每回合给几次免费刷新，平时 0）、shop_level（商店按高几级的概率出牌，平时 0）、
##   sell_at_cost（大于 0 时按原价卖出，平时 0）、xp_to_2 … xp_to_7（升到这一级要的经验）；
## - 对手的档 opponent_tier（冒险模式，几个固定值取小的）；
## - 权重（不取整）：ODDS，商店一格出各星级的权重。
const COSTS := ["refresh_cost", "level_cost", "buy_cost"]
const ODDS := ["odds_1", "odds_2", "odds_3", "odds_4", "odds_5"]
## 几个固定值时取小的（对玩家有利）
const LOWER_BETTER := ["refresh_cost", "level_cost", "buy_cost", "opponent_tier"]
## 全部能改的数（天赋的写法检查用）
const STATS := ["refresh_cost", "level_cost", "buy_cost", "sell_price", "round_gold", "round_xp", "interest", "interest_cap",
	"slots", "round_free_refreshes", "shop_level", "sell_at_cost", "xp_to_2", "xp_to_3", "xp_to_4", "xp_to_5", "xp_to_6",
	"xp_to_7", "opponent_tier", "odds_1", "odds_2", "odds_3", "odds_4", "odds_5"]
## 商店按高于满级的概率出牌时，每高一级 5★ 的概率加多少（别的星级按比例少）
const OVER_LEVEL_5STAR := 0.1
## 天赋一次摆几个位置、一共几张（每个位置明的一张、盖着的一张）
const TALENT_SLOTS := 3
const TALENT_OFFER := 6
## 玩家的操作（方法名）：做成之后调 on_op。流程调的（start_round、offer_talents、after_battle、gain、lose、replace）不算
const PLAYER_OPS := ["refresh", "set_locked", "buy", "buy_level", "sell", "drop", "split", "unequip", "sort_hand", "use",
	"choose_card", "discard_talent", "choose_talent", "choose_event", "event_step", "skip_event", "debug_gold", "debug_life", "debug_card",
	"debug_item", "debug_event", "debug_talent", "debug_next_talent"]


## 一个操作的结果：reason 不为空就是没做（原因见文件开头），events 是发生了什么
class Outcome:
	var reason := ""
	var events: Array = []

	func _init(why := "", happened: Array = []) -> void:
		reason = why
		events = happened

	func ok() -> bool:
		return reason == ""


var config: RunConfig
## 回合，从 1 起（0 是还没开局）
var turn := 0
var gold := 0
var xp := 0
var level := 1
## 按玩家存的数：开局时从设定里复制的经济规则（data/economy.json 的字段），规则只读这一份，以后天赋改它
var economy := {}
## 下面三项由天赋现算（TalentEngine.rebuild），不存档：
## 金币的下限：花完不能低于它（平时 0，透支的天赋让它小于 0）
var gold_floor := 0
## 改数的条目（3.7）：每条 {stat, op, value, talent}，stat 见上面，op 是 add（加减）、mul（乘除）、set（变为固定值），
## talent 是哪条天赋给的
var modifiers: Array = []
## 这个回合不能做的操作：refresh、buy、level_up、sell（平时是空的）
var blocked: Array = []
## 全队的加成有哪几条：每条 {talent, effect}（天赋的 id、那一条效果），给场上的牌的标签由 TalentEngine.team_tags 按阵容现算
var team: Array = []
## 负债：这个回合开始时（发完钱、回合开始时的天赋做完）金币小于 0。透支的天赋按它禁止操作
var debt := false
var pool: CardPool
## 商店：角色格在前、装备格在后，每格是卡牌 id 或 ""（买走了、刷不出）
var shop: Array = []
## 这一批刷出来时每格这种牌在牌库里的张数（含商店里的，买了不变；界面的"▮B/C"）
var shop_stock: Array = []
var locked := false
## 免费刷新的次数，手动刷新时先用它
var free_refreshes := 0
## 手牌：有顺序，没有上限，每项一张牌（见文件开头）
var hand: Array = []
## 队列：LINEUP_SIZE 格，每格是 {}（空）或一个角色（可以带装备），中间可以空着
var lineup_slots: Array = []
## 生命和上限（由流程给；不是冒险模式时都是 0）
var life := 0
var max_life := 0
## 待选的天赋（见文件开头）：排队，第一项是现在要选的；每项 {stage: 第几次, quality, slots: 3 个位置，每个 [最上面的, 下面的]}
var pending_talents: Array = []
## 待选的牌（见文件开头）：后来的在后面，最后一项是现在要选的；
## 卡包 {kind: "pack", item: 卡包 id, cards: 摆出来的几张}；天赋给的 {kind: "pick", talent, cards, gain: 选中的拿几张}；
## 置换 {kind: "swap", item: 效果牌或事件的 id, cards}；事件给的 {kind: "event", event, cards}
var pending_cards: Array = []
## 待处理的事件（见文件开头）：排队，第一项是现在的；每项 {offer: [两个事件的 id], event: 选了哪个（没选是 ""）, steps: 办了几步}
var pending_events: Array = []
## 处理过的事件（按先后）：每项 {event, turn, steps: 办了几步, end: done 办过、skip 放弃}。办过的这一局不再出（AdventureRun 抽的时候看）
var event_log: Array = []
## 调试控制台指定的下一个事件（debug_event）：下一个事件的回合摆出的两个里先放它（AdventureRun 抽的时候用掉）；没有是 ""
var next_event := ""
## 调试控制台指定的下一次天赋（debug_next_talent）：下一次摆天赋时第一张是它（不管品质和这一次能不能出；那时已经不在天赋池里就不放），
## 摆的时候用掉；没有是 ""
var next_talent := ""
## 选了的天赋（按选的先后），每项 {id, turn: 第几回合选的, stage: 第几次天赋, from: 别的天赋给的是那条的 id、自己选的是 "",
## counts: 每条效果遇到了几次（every 用）, fired: 每条效果触发了几次（limit 用）, kept: 记住的牌, stored: 存入的金币}
var talents: Array = []
## 天赋池：还能出现的天赋（每种 1 张，自己的随机数）。摆出来的算拿出，删掉的这一局移除，选了的不再放回
var talent_pool: CardPool
## 三次天赋的品质（1 银、2 金、3 彩）：开局从设定复制，"下一个天赋的品质升 / 降一档"改的是这一份
var talent_order: Array = []
## 玩家自己的随机数（天赋的随机金币、概率）；牌库、天赋池的在它们自己里面
var rng := RandomNumberGenerator.new()
## 玩家的操作做成之后调用一次：on_op.call(操作名, 参数, 发生了什么)，操作名是方法名，参数照调用时的原样。不存档
var on_op := Callable()


func _init(run_config: RunConfig) -> void:
	config = run_config
	economy = config.economy.duplicate(true)
	gold = int(economy.start_gold)
	pool = CardPool.new(config.full_pool(), hash([config.rng_seed, "pool"]))
	rng.seed = hash([config.rng_seed, "player"])
	var ids := {}
	for id in config.talents:
		ids[id] = 1
	talent_pool = CardPool.new(ids, hash([config.rng_seed, "talents"]))
	talent_order = config.talent_order.duplicate()
	for i in LINEUP_SIZE:
		lineup_slots.append({})


# ---- 数值（3.7）----

## 一个整数被改过之后是多少：先加减、再乘除、取整一次（四舍五入、半数进一；花费最低是 0），
## 有"变为固定值"的最后盖掉（几个时取对玩家有利的：花费、对手的档取小的，别的取大的）。和条目的先后无关
func stat(name: String, base: float) -> int:
	var parts := _modified(name, base)
	var value := floori(parts[0] + 0.5 + 1e-9)
	if name in COSTS:
		value = maxi(value, 0)
	if parts[1]:
		value = int(parts[1].min() if name in LOWER_BETTER else parts[1].max())
	return value


## 一个权重被改过之后是多少：同 stat，但不取整，不低于 0
func weight(name: String, base: float) -> float:
	var parts := _modified(name, base)
	return maxf(parts[1].max() if parts[1] else parts[0], 0.0)


## [加减、乘除之后的数, 固定值的列表]
func _modified(name: String, base: float) -> Array:
	var add := 0.0
	var times := 1.0
	var fixed := []
	for m in modifiers:
		if m.stat != name:
			continue
		match m.op:
			"add":
				add += m.value
			"mul":
				times *= m.value
			"set":
				fixed.append(m.value)
	return [(base + add) * times, fixed]


# ---- 价格和收入的出口（界面显示、能不能、实际扣钱都问这里）----

## 买一张牌的价格（原价是星级）
func buy_cost(id: String) -> int:
	return stat("buy_cost", CardDB.card(id).star)


## 卖一张牌得多少（觉醒的是 3 倍；有"按原价卖出"的天赋时是原价）；效果牌是 0（卖出价格的加成也不算）
func sell_price(id: String) -> int:
	if ItemDB.has(id):
		return 0
	var each: int = CardDB.card(id).star if stat("sell_at_cost", 0) > 0 else int(economy.sell)
	return stat("sell_price", each * _copies(id))


## 原价：星级（觉醒的 3 倍），清仓按它卖
func cost_price(id: String) -> int:
	return CardDB.card(id).star * _copies(id)


## 手动刷新一次的价格；有免费次数时是 0
func refresh_cost() -> int:
	return 0 if free_refreshes > 0 else stat("refresh_cost", int(economy.refresh))


## 升一级的价格：升到下一级还差的经验（1 金币 1 点）；满级是 0
func level_cost() -> int:
	return 0 if level >= MAX_LEVEL else stat("level_cost", xp_needed() - xp)


## 升到下一级一共要的经验（满级是 0）
func xp_needed() -> int:
	return xp_to_next(level)


## 从 lv 级升到下一级要的经验（满级是 0；概率表用）
func xp_to_next(lv: int) -> int:
	return 0 if lv >= MAX_LEVEL else stat("xp_to_%d" % (lv + 1), int(economy.xp[lv - 1]))


## 进入下一回合时的利息（按现在手里的金币）：每满 interest_step 给 1 个，不超过上限
func interest() -> int:
	return stat("interest", mini(floori(maxi(gold, 0) / float(economy.interest_step)), interest_cap()))


func interest_cap() -> int:
	return stat("interest_cap", int(economy.interest_cap))


## 离下一档利息还差几金币；已经到上限是 0
func interest_gap() -> int:
	var step := int(economy.interest_step)
	var tiers := floori(maxi(gold, 0) / float(step))
	return 0 if tiers >= interest_cap() else (tiers + 1) * step - gold


## 利息到了第几档（不超过上限；界面的利息金币亮几枚）
func interest_tier() -> int:
	return mini(floori(maxi(gold, 0) / float(economy.interest_step)), interest_cap())


## 一档给几个利息（平时 1；利息翻倍的天赋是 2，界面上每枚利息金币画成叠着的两枚）
func interest_per_tier() -> int:
	return stat("interest", 1)


## 往下一档走了多少（0 到 1；界面上下一枚利息金币从下往上涂多少）；已经到上限是 0
func interest_progress() -> float:
	if interest_tier() >= interest_cap():
		return 0.0
	var step := float(economy.interest_step)
	return (maxi(gold, 0) - interest_tier() * step) / step


## 每回合给的金币
func round_gold() -> int:
	return stat("round_gold", int(economy.round_gold))


## 每回合给的经验（满级不再给）
func round_xp() -> int:
	return 0 if level >= MAX_LEVEL else stat("round_xp", int(economy.round_xp))


## 上阵人数：解锁了队列的前几格
func slots() -> int:
	return slots_at(level)


## lv 级的上阵人数（概率表用）
func slots_at(lv: int) -> int:
	return clampi(stat("slots", int(economy.slots[lv - 1])), 0, LINEUP_SIZE)


## 第 i 个卡位（从 0 数）几级解锁（按现在的上阵人数的算法）；到满级也解锁不了是 0
func unlock_level(i: int) -> int:
	for lv in range(1, MAX_LEVEL + 1):
		if slots_at(lv) > i:
			return lv
	return 0


## 现在的等级商店一格出各星级的权重（1★ … 5★）
func shop_odds() -> Array:
	return odds_at(level)


## lv 级商店一格出各星级的权重。有"按高几级的概率出牌"（shop_level）时用高几级的那一行；
## 高过满级的每一级，5★ 的概率再加 OVER_LEVEL_5STAR（别的星级按比例少）
func odds_at(lv: int) -> Array:
	var shifted := lv + stat("shop_level", 0)
	var row: Array = economy.odds[clampi(shifted, 1, MAX_LEVEL) - 1]
	var odds := []
	for star in 5:
		odds.append(weight(ODDS[star], row[star]))
	if shifted <= MAX_LEVEL:
		return odds
	var total := 0.0
	for w in odds:
		total += w
	var top: float = odds[4] / total if total > 0 else 0.0
	var raised := minf(top + OVER_LEVEL_5STAR * (shifted - MAX_LEVEL), 1.0)
	var rest := (1.0 - raised) / (1.0 - top) / total if top < 1.0 else 0.0
	return odds.slice(0, 4).map(func(w): return w * rest) + [raised]


## lv 级商店一格出各星级的概率（权重放大到加起来是 1；概率表用）
func odds_percent(lv: int) -> Array:
	var odds := odds_at(lv)
	var total := 0.0
	for w in odds:
		total += w
	return odds.map(func(w): return w / total if total > 0 else 0.0)


## 花 cost 之后不低于金币的下限
func can_afford(cost: int) -> bool:
	return gold - cost >= gold_floor


# ---- 查询 ----

## 自己有几张这种牌（场上加手牌；觉醒的算 3 张，角色带的装备也算）
func owned(id: String) -> int:
	var base := CardDB.base_id(id)
	var count := 0
	for item in hand + lineup_slots:
		if _kind(item) != "" and CardDB.base_id(item.card) == base:
			count += _copies(item.card)
		if equip_id(item) == base:
			count += 1
	return count


## 一种牌一共几张（界面的"▮B/C"的 C）
func total_copies(id: String) -> int:
	return config.copies(id)


## 这种牌还有几张不在自己手里：牌库里剩的（负数算 0）加商店里摆着的（细看面板的"牌库"）
func stock(id: String) -> int:
	var base := CardDB.base_id(id)
	return pool.left(base) + shop.count(base)


## 现在要选的天赋（待选的天赋的第一项），没有是 {}
func talent_offer() -> Dictionary:
	return pending_talents[0] if pending_talents else {}


## 现在要选的牌（待选的牌最上面那项），没有是 {}
func card_offer() -> Dictionary:
	return pending_cards[-1] if pending_cards else {}


## 有没有等着选的：天赋没选是 pending_talent，事件没处理完是 pending_event，牌没选完是 pending_cards（几样都有时按这个先后），
## 都没有是 ""。选对手、开战看它（界面按它写"先选天赋""先处理事件"还是"先选完牌"）
func waiting() -> String:
	if pending_talents:
		return "pending_talent"
	if pending_events:
		return "pending_event"
	return "pending_cards" if pending_cards else ""


func can_refresh() -> String:
	if pending_cards:
		return "pending_cards"
	if "refresh" in blocked:
		return "blocked"
	return "" if can_afford(refresh_cost()) else "no_gold"


func can_buy(slot: int) -> String:
	if slot < 0 or slot >= shop.size() or shop[slot] == "":
		return "empty"
	if pending_cards:
		return "pending_cards"
	if "buy" in blocked:
		return "blocked"
	return "" if can_afford(buy_cost(shop[slot])) else "no_gold"


func can_buy_level() -> String:
	if "level_up" in blocked:
		return "blocked"
	if level >= MAX_LEVEL:
		return "max_level"
	return "" if can_afford(level_cost()) else "no_gold"


func can_sell(at: Array) -> String:
	var item := item_at(at)
	if item.is_empty() or at[0] == SHOP:
		return "empty"
	var id = item.get("card")
	if _kind(item) == "" and not (id is String and ItemDB.has(id)):
		return "unknown"
	if item.get(SWAPPING, false):
		return "pending_cards"
	return "blocked" if "sell" in blocked else ""


## 能不能把 from 的牌放到 to（拖动时哪些区域亮）。from 是商店时先看买不买得起
func can_drop(from: Array, to: Array) -> String:
	if from[0] == SHOP:
		var why := can_buy(from[1])
		if why:
			return why
	elif item_at(from).is_empty():
		return "empty"
	return _can_place(item_at(from), from, to)


## 能不能把 from 来的 item 放到 to（can_drop、can_choose_card 的后一半）：手牌里挪到原处是 same；上场、装备的条件
func _can_place(item: Dictionary, from: Array, to: Array) -> String:
	match to[0]:
		HAND:
			if from[0] == HAND and _hand_slot(to[1], hand.size() - 1) == from[1] and equip_id(item) == "":
				return "same"
			return "" if from[0] == HAND or _kind(item) != "" else "unknown"
		LINEUP:
			if _kind(item) == "":
				return "unknown"
			if to[1] < 0:
				return "no_slot"
			if to[1] >= slots():
				return "locked_slot"
			if from == to:
				return "same"
			if _kind(item) == "equipment" and lineup_slots[to[1]].is_empty():
				return "no_target"
			return ""
	return "invalid"


## 第一个空的、解锁了的卡位（双击上场用），没有是 -1
func first_empty_slot() -> int:
	for i in slots():
		if lineup_slots[i].is_empty():
			return i
	return -1


## 一个位置上的牌（没有是 {}；商店的是一张新的牌 new_item）；[区域, 下标, EQUIP] 是那个角色身上装着的装备（没有是 {}）
func item_at(at: Array) -> Dictionary:
	var list := _zone(at[0])
	var i: int = at[1]
	if i < 0 or i >= list.size():
		return {}
	if at[0] == SHOP:
		return new_item(list[i]) if list[i] != "" else {}
	var item: Dictionary = list[i]
	return item.get("equip", {}) if at.size() > 2 and at[2] == EQUIP else item


## 一张新的牌（买来的、拿到的）：角色 {card, tags: [], equip: {}}，装备、效果牌 {card, tags: []}
static func new_item(id: String) -> Dictionary:
	var item := {"card": id, "tags": []}
	if CardDB.has(id) and CardDB.card(id).type == "character":
		item["equip"] = {}
	return item


## 一项带着的装备的 id，没带是 ""
static func equip_id(item: Dictionary) -> String:
	return item.get("equip", {}).get("card", "")


## 一个位置上的牌现在的全部标签（卡面、细看面板、战斗都按它算）：{card: 角色的, equip: 装备的}。角色的是牌自己的，
## 场上的再接上全队的加成现算的；单独的装备是 {card: [], equip: 它自己的}（同卡牌节点的 [角色 id, 装备 id]）；没有牌、效果牌是两个空的
func tags_at(at: Array) -> Dictionary:
	var team := TalentEngine.team_tags(self) if at[0] == LINEUP else {}
	return _tags_of(item_at(at), team.get(at[1], []))


## 交给战斗：BattleSim 要的 [[角色 id, 装备 id, 角色的标签, 装备的标签], ...]（标签见 tags_at），只算解锁了的卡位，
## 空格去掉、后面的往前补
func lineup() -> Array:
	var team := TalentEngine.team_tags(self)
	var units := []
	for i in slots():
		var unit: Dictionary = lineup_slots[i]
		if not unit.is_empty():
			var tags := _tags_of(unit, team.get(i, []))
			units.append([unit.card, equip_id(unit), tags.card, tags.equip])
	return units


func _tags_of(item: Dictionary, team_tags: Array) -> Dictionary:
	match _kind(item):
		"character":
			return {"card": item.tags.duplicate(true) + team_tags, "equip": item.equip.get("tags", []).duplicate(true)}
		"equipment":
			return {"card": [], "equip": item.tags.duplicate(true)}
	return {"card": [], "equip": []}


# ---- 操作 ----

## 进入下一个回合。第 1 回合（开局）：商店刷一批。
## 第 2 回合起：先按上一回合结束时的金币给利息，再发每回合的金币和经验（够了自动升级）、免费刷新的次数；
## 商店没锁就免费换一批，锁了就不换，然后解锁；场上带着成长装备的角色战斗力永久加一次（_grow）。之后是天赋的"每回合开始时"。
## 最后记下这时是不是负债，重算天赋一直生效的（限时的到期、负债时禁止的）
func start_round() -> Outcome:
	var events := []
	turn += 1
	events.append({"type": "round", "turn": turn})
	if turn > 1:
		var bonus := interest()
		if bonus:
			gold += bonus
			events.append({"type": "interest", "gold": bonus})
		var income := round_gold()
		if income:
			gold += income
			events.append({"type": "income", "gold": income})
		events.append_array(_gain_xp(round_xp()))
		var free := stat("round_free_refreshes", 0)
		if free > 0:
			free_refreshes += free
			events.append({"type": "free_refreshes", "count": free})
	if locked:
		locked = false
		events.append({"type": "lock", "locked": false})
	else:
		_refill()
		events.append({"type": "refresh", "source": "auto", "cost": 0, "shop": shop.duplicate()})
	events.append_array(_grow())
	TalentEngine.react(self, events)
	debt = gold < 0
	TalentEngine.rebuild(self)
	return Outcome.new("", events)


## 手动刷新：有免费次数先用免费的，否则花刷新价格；先把商店里剩下的放回牌库再抽。刷新后不再锁定
func refresh() -> Outcome:
	var why := can_refresh()
	if why:
		return Outcome.new(why)
	var events := []
	var cost := refresh_cost()
	var source := "manual"
	if free_refreshes > 0:
		free_refreshes -= 1
		source = "free"
	gold -= cost
	_refill()
	events.append({"type": "refresh", "source": source, "cost": cost, "shop": shop.duplicate()})
	if locked:
		locked = false
		events.append({"type": "lock", "locked": false})
	return _done("refresh", [], _finish(events))


## 锁定、解锁商店：锁定后下一回合不换
func set_locked(on: bool) -> Outcome:
	if pending_cards:
		return Outcome.new("pending_cards")
	if locked == on:
		return Outcome.new("same")
	locked = on
	return _done("set_locked", [on], Outcome.new("", [{"type": "lock", "locked": on}]))


## 买商店第 slot 格，放进手牌末尾（等于 drop([SHOP, slot], [HAND, 末尾])）；买走的格子空着，不补
func buy(slot: int) -> Outcome:
	return _done("buy", [slot], _drop([SHOP, slot], [HAND, hand.size()]))


## 买一整级：花"升到下一级还差的经验"，升级不刷新商店
func buy_level() -> Outcome:
	var why := can_buy_level()
	if why:
		return Outcome.new(why)
	var cost := level_cost()
	gold -= cost
	xp = 0
	level += 1
	return _done("buy_level", [], _finish([{"type": "level_up", "level": level, "source": "buy", "cost": cost}]))


## 卖一张手牌或场上的牌：得卖出价格，牌回牌库（觉醒的 3 张）；带着的装备留下，变成手牌里的一张。效果牌得 0 金币，不回牌库
func sell(at: Array) -> Outcome:
	var why := can_sell(at)
	if why:
		return Outcome.new(why)
	var id: String = item_at(at).card
	var price := sell_price(id)
	gold += price
	var events: Array = [{"type": "sell", "card": id, "from": at, "price": price}]
	events.append_array(_lose(at, CardPool.RETURN))
	return _done("sell", [at], _finish(events))


## 摆阵（3.3 的表）：把 from 的牌放到 to。
## - 手牌的角色 → 卡位：空的上场（带着装备）；有人的替换，原来的人带着装备回到手牌里这张牌原来的位置；
## - 手牌的装备 → 有人的卡位：装备上，原来的装备回到手牌里这张牌原来的位置；
## - 场上的角色 → 另一个卡位：空的移过去，有人的互换（各带各的装备）；
## - 场上的角色 → 手牌、手牌里带装备的角色 → 手牌（放回原处也算）：角色和装备拆成两张手牌，装备紧跟在角色后面；
##   别的手牌 → 手牌：调整顺序；
## - 商店的牌 → 手牌、卡位：先买，再按上面对应的一条（被换下来的放在手牌末尾）；买不起整个操作不发生。
func drop(from: Array, to: Array) -> Outcome:
	return _done("drop", [from, to], _drop(from, to))


## drop、buy 的里面
func _drop(from: Array, to: Array) -> Outcome:
	var why := can_drop(from, to)
	if why:
		return Outcome.new(why)
	var events := []
	var item: Dictionary
	var back := hand.size()  # 被换下来的牌放回手牌的位置
	match from[0]:
		SHOP:
			var id: String = shop[from[1]]
			var cost := buy_cost(id)
			gold -= cost
			shop[from[1]] = ""
			events.append({"type": "buy", "slot": from[1], "card": id, "cost": cost})
			item = new_item(id)
		HAND:
			item = hand[from[1]]
			hand.remove_at(from[1])
			back = from[1]
		LINEUP:
			item = lineup_slots[from[1]]
			lineup_slots[from[1]] = {}
	events.append_array(_place(item, from, to, back))
	events.append_array(_merge())
	return _finish(events)


## 手牌里带装备的角色拆开：角色留在原处，装备（带着自己的标签）放在它后面
func split(i: int) -> Outcome:
	var item := item_at([HAND, i])
	if item.is_empty():
		return Outcome.new("empty")
	if _kind(item) != "character" or item.equip.is_empty():
		return Outcome.new("no_equip")
	var equip: Dictionary = item.equip
	item.equip = {}
	hand.insert(i + 1, equip)
	return _done("split", [i], Outcome.new("", [{"type": "unequip", "card": equip.card, "from": [HAND, i], "to": [HAND, i + 1]}]))


## 场上第 k 格的角色卸下装备：装备放在手牌末尾，角色留在场上
func unequip(k: int) -> Outcome:
	var item := item_at([LINEUP, k])
	if item.is_empty():
		return Outcome.new("empty")
	if item.equip.is_empty():
		return Outcome.new("no_equip")
	var equip: Dictionary = item.equip
	item.equip = {}
	hand.append(equip)
	return _done("unequip", [k], _finish([{"type": "unequip", "card": equip.card, "from": [LINEUP, k], "to": [HAND, hand.size() - 1]}]))


## 整理手牌：按图鉴的默认顺序（卡牌序号，角色在前、装备在后；带装备的角色按角色算），一样的保持原来的先后；
## 认不出的牌放在最后、保持原来的先后
func sort_hand() -> Outcome:
	var order := range(hand.size())
	var key := func(i: int) -> Array:
		var item: Dictionary = hand[i]
		return [1, 0, i] if _kind(item) == "" else [0, CardDB.card(item.card).no, i]
	order.sort_custom(func(a, b): return key.call(a) < key.call(b))
	if order == range(hand.size()):
		return Outcome.new("same")
	hand.assign(order.map(func(i): return hand[i]))
	return _done("sort_hand", [], Outcome.new("", [{"type": "sort"}]))


## 拿到一张牌（3.8）：从牌库拿出（普通 1 张，觉醒 3 张，不够就欠着），放进手牌末尾，检查合成。一次给几张就调用几次。
## 效果牌也走这里：不在牌库里，直接放进手牌末尾
func gain(id: String) -> Outcome:
	if not ItemDB.has(id) and not CardDB.has(id):
		return Outcome.new("unknown")
	return _finish(_gain(id))


## 拿走一张牌（3.8）：从手牌或场上去掉，按去向（CardPool.RETURN 回牌库、CardPool.REMOVE 这一局移除）处理；
## 带着的装备留在手牌
func lose(at: Array, to := CardPool.RETURN) -> Outcome:
	var item := item_at(at)
	if item.is_empty() or at[0] == SHOP:
		return Outcome.new("empty")
	if _kind(item) == "":
		return Outcome.new("unknown")
	return _finish(_lose(at, to))


## 原地换一张牌（3.8）：位置、装备、标签不变，旧的按去向处理，新的从牌库拿出；觉醒的换完仍是觉醒的
## （旧的还 3 张、新的拿 3 张）；换完检查合成。id 给原卡或觉醒牌都行；at 可以是角色身上的装备 [区域, 下标, EQUIP]
func replace(at: Array, id: String, to := CardPool.RETURN) -> Outcome:
	var item := item_at(at)
	if item.is_empty() or at[0] == SHOP:
		return Outcome.new("empty")
	if _kind(item) == "" or not CardDB.has(id):
		return Outcome.new("unknown")
	if CardDB.card(id).type != _kind(item):
		return Outcome.new("wrong_type")
	return _finish(_replace(at, id, to))


## 原地换（replace 的里面，不检查、不触发天赋）
func _replace(at: Array, id: String, to := CardPool.RETURN) -> Array:
	var item := item_at(at)
	var old: String = item.card
	var new_id := CardDB.form(id, CardDB.is_awakened(old))
	pool.put(CardDB.base_id(old), _pooled(old), to)
	pool.take(CardDB.base_id(new_id), _pooled(new_id))
	item.card = new_id
	var events: Array = [{"type": "replace", "at": at, "old": old, "card": new_id}]
	events.append_array(_merge())
	return events


## 能不能用手牌第 i 张效果牌：卡包要在牌库里抽得出至少一张；快速升级要没满级、没超过能用的等级、这个回合能升级；
## 清仓要场上有角色；对着目标用的：没给目标 at 时看有没有能用的目标（targets，没有是 no_target），给了时看能不能对它用（invalid）
func can_use(i: int, at := []) -> String:
	var item := item_at([HAND, i])
	if item.is_empty():
		return "empty"
	if not ItemDB.has(item.card):
		return "unknown"
	var def := ItemDB.item(item.card)
	match def.kind:
		"pack":
			return "" if pool.has_any(CardPool.card_filter(def.filter)) else "no_cards"
		"level":
			if "level_up" in blocked:
				return "blocked"
			return "max_level" if level >= MAX_LEVEL or level > def.max_level else ""
		"clearance":
			return "" if lineup() else "no_units"
		"target":
			if at.is_empty():
				return "" if targets(i) else "no_target"
			return _aim(def.target, def, at)
	return "unknown"


## 手牌第 i 张对着目标用的效果牌现在能用在哪些牌上：场上的（卡位从前往后）、再手牌里的（从前往后）；装备的效果牌是单独的装备和
## 角色身上装着的（[区域, 下标, EQUIP]）。不是这种效果牌是 []
func targets(i: int) -> Array:
	var item := item_at([HAND, i])
	if item.is_empty() or not ItemDB.has(item.card) or ItemDB.item(item.card).kind != "target":
		return []
	var def := ItemDB.item(item.card)
	var found := []
	for zone in [LINEUP, HAND]:
		for k in _zone(zone).size():
			for at in [[zone, k], [zone, k, EQUIP]]:
				if not (zone == HAND and k == i) and _aim(def.target, def, at) == "":
					found.append(at)
	return found


## 对着一张牌做的 act（效果牌、事件的）能不能对 at 的牌做：先看 target 写的类型（一种或几种）、星级的范围、觉醒的行不行
## （awakened 为 false 时不行），再问这种效果自己的条件（TalentEngine.aim）
func _aim(target: Dictionary, act: Dictionary, at: Array) -> String:
	if at.size() < 2 or at[0] == SHOP or not at[0] in [HAND, LINEUP] or not at[1] is int \
			or at.size() > 3 or at.size() > 2 and at[2] != EQUIP:
		return "invalid"
	var item := item_at(at)
	var types: Array = target.type if target.type is Array else [target.type]
	if not _kind(item) in types or not target.get("awakened", true) and CardDB.is_awakened(item.card):
		return "invalid"
	var star: int = CardDB.card(item.card).star
	var stars: Array = target.star if target.get("star") is Array else [target.get("star", 1), target.get("star", 5)]
	if star < stars[0] or star > stars[1]:
		return "invalid"
	return TalentEngine.aim(self, act, at)


## 用掉手牌第 i 张效果牌。卡包是打开：按条件从牌库抽几种不同的（按剩余张数和星级的倍数加权，不够有几张出几张），
## 拿出牌库，放在待选的牌的最上面（已经有没选完的也能开）。快速升级：立即升 1 级（经验留着）。清仓：场上的角色和装备都按原价卖出。
## 对着目标用的：at 是目标（用之前的位置），先拿掉这张效果牌，再对目标做（TalentEngine.act）
func use(i: int, at := []) -> Outcome:
	var why := can_use(i, at)
	if why:
		return Outcome.new(why)
	var id: String = hand[i].card
	var def := ItemDB.item(id)
	if def.kind == "target" and at.is_empty():
		return Outcome.new("invalid")
	var used := {"type": "use", "card": id, "from": [HAND, i]}
	var events: Array = [used]
	hand.remove_at(i)
	match def.kind:
		"pack":
			var stars: Array = def.star_weights
			var cards := pool.draw_distinct(def.count, CardPool.card_filter(def.filter), func(c): return float(stars[CardDB.card(c).star - 1]))
			for c in cards:
				pool.take(c)
			pending_cards.append({"kind": "pack", "item": id, "cards": cards})
			used["cards"] = cards.duplicate()
		"level":
			level += 1
			events.append({"type": "level_up", "level": level, "source": "item", "cost": 0})
			events.append_array(_xp_levels())
		"clearance":
			events.append_array(_sell_at_cost([LINEUP]))
		"target":
			var target: Array = at.duplicate()
			if target[0] == HAND and target[1] > i:
				target[1] -= 1
			used["at"] = target
			events.append_array(TalentEngine.act(self, def, target, id))
	return _done("use", [i, at] if def.kind == "target" else [i], _finish(events))


## 能不能选待选的牌最上面那项的第 index 张、放到 to（不给是进手牌末尾）：放的规则同从商店拖（_can_place，拖动时哪些区域亮）；
## 置换的不能放（invalid，只能点）
func can_choose_card(index: int, to := []) -> String:
	var head := card_offer()
	if head.is_empty():
		return "empty"
	if index < 0 or index >= head.cards.size():
		return "invalid"
	if to.is_empty():
		return ""
	if head.kind == "swap" or to.size() != 2 or not to[1] is int:
		return "invalid"
	return _can_place(new_item(head.cards[index]), [PENDING, index], to)


## 选待选的牌最上面那项（卡包、天赋给的、置换、事件给的）的第 index 张：选中的那张走"拿到一张牌"的入口（检查合成；天赋给的拿 gain 张），
## 置换的原地换掉带着标记的那一项（找不到时当作拿到一张）；其余放回牌库；下面那项露出来。
## 给了 to（拖到场上、手牌里）：这一张按从商店拖放过去（空卡位、替换、装备上、手牌里的位置），天赋给的其余几张进手牌末尾；
## 这一张正好凑够三张合成时不放，照常进手牌末尾（只算选中）
func choose_card(index: int, to := []) -> Outcome:
	var why := can_choose_card(index, to)
	if why:
		return Outcome.new(why)
	var head := card_offer()
	pending_cards.pop_back()
	for c in head.cards:
		pool.put(CardDB.base_id(c), _copies(c))
	var card: String = head.cards[index]
	var chosen := {"type": "choose", "kind": head.kind, "index": index, "card": card}
	match head.kind:
		"pack", "swap":
			chosen["item"] = head.item
		"pick":
			chosen["talent"] = head.talent
		"event":
			chosen["event"] = head.event
	var events: Array = [chosen]
	var marked := swapping_at()
	var count: int = head.get("gain", 1)
	if head.kind == "swap" and marked:
		item_at(marked).erase(SWAPPING)
		events.append_array(_replace(marked, card))
		count = 0
	elif to and not _would_merge(card):
		pool.take(CardDB.base_id(card), _pooled(card))
		events.append_array(_place(new_item(card), [PENDING, index], to, hand.size()))
		events.append_array(_merge())
		count -= 1
	for n in count:
		events.append_array(_gain(card))
	return _done("choose_card", [index, to] if to else [index], _finish(events))


## 再拿到一张 id 会不会正好凑够三张合成：场上加手牌已经有两张同样的普通角色（被置换、等着选的不算，同 _triple）
func _would_merge(id: String) -> bool:
	if not CardDB.has(id) or CardDB.card(id).type != "character" or CardDB.is_awakened(id) or CardDB.awakened_id(id) == "":
		return false
	return (hand + lineup_slots).filter(func(item): return item.get("card", "") == id and not item.get(SWAPPING, false)).size() >= 2


## 带着置换标记（被置换、等着选）的那一项的位置（场上、手牌；角色身上的装备是 [区域, 下标, EQUIP]），没有是 []；
## 页面在待选的那一块写"换掉 X"
func swapping_at() -> Array:
	for zone in [LINEUP, HAND]:
		var list := _zone(zone)
		for k in list.size():
			if list[k] is Dictionary and list[k].get(SWAPPING, false):
				return [zone, k]
			if list[k] is Dictionary and list[k].get("equip", {}).get(SWAPPING, false):
				return [zone, k, EQUIP]
	return []


## 天赋的回合（第 stage 次）摆出 6 张：从天赋池里这一次能出、这个品质（talent_order）的天赋里抽 6 种不同的，
## 前 3 张是 3 个位置上明的，后 3 张各盖在下面；不够 6 张时先保证明的。排进待选的天赋。
## 调试控制台指定了下一次天赋（next_talent）、它还在天赋池里时，第一张（第 1 个位置明的那张）是它，其余照常抽；用掉
func offer_talents(stage: int) -> Outcome:
	if stage < 1 or stage > talent_order.size():
		return Outcome.new("invalid")
	var quality: int = talent_order[stage - 1]
	var first := [next_talent] if next_talent != "" and talent_pool.left(next_talent) > 0 else []
	next_talent = ""
	var ids: Array = first + talent_pool.draw_distinct(TALENT_OFFER - first.size(),
		func(id): return not id in first and TalentEngine.offerable(self, id, stage, quality))
	if ids.is_empty():
		return Outcome.new("no_cards")
	var slots := []
	for p in TALENT_SLOTS:
		slots.append([])
	for k in ids.size():
		talent_pool.take(ids[k])
		slots[k % TALENT_SLOTS].append(ids[k])
	pending_talents.append({"stage": stage, "quality": quality, "slots": slots})
	return Outcome.new("", [{"type": "offer", "kind": "talent", "stage": stage, "quality": quality, "slots": slots.duplicate(true)}])


## 能不能删现在要选的天赋第 pos 个位置最上面那张：连盖着的一共只剩 1 张时不能删
func can_discard_talent(pos: int) -> String:
	var offer := talent_offer()
	if offer.is_empty():
		return "empty"
	var slots: Array = offer.slots
	if pos < 0 or pos >= slots.size() or slots[pos].is_empty():
		return "invalid"
	var left := 0
	for slot in slots:
		left += slot.size()
	return "last" if left <= 1 else ""


## 删掉第 pos 个位置最上面的天赋：这一局移除，下面那张露出来
func discard_talent(pos: int) -> Outcome:
	var why := can_discard_talent(pos)
	if why:
		return Outcome.new(why)
	var slot: Array = talent_offer().slots[pos]
	var id: String = slot.pop_front()
	talent_pool.put(id, 1, CardPool.REMOVE)
	return _done("discard_talent", [pos], Outcome.new("", [{"type": "discard", "index": pos, "talent": id, "next": slot[0] if slot else ""}]))


## 选现在要选的天赋第 index 个位置最上面那张：其余放回天赋池，拿到它（拿到时的效果立刻做，按选的那一刻的状态算）
func choose_talent(index: int) -> Outcome:
	var head := talent_offer()
	if head.is_empty():
		return Outcome.new("empty")
	if index < 0 or index >= head.slots.size() or head.slots[index].is_empty():
		return Outcome.new("invalid")
	var id: String = head.slots[index][0]
	pending_talents.pop_front()
	for slot in head.slots:
		for other in slot:
			if other != id:
				talent_pool.put(other)
	var events: Array = [{"type": "choose", "kind": "talent", "index": index, "talent": id}]
	events.append_array(TalentEngine.take(self, id, head.stage))
	return _done("choose_talent", [index], _finish(events))


# ---- 特殊事件（docs/plans/events.md；定义在 RunConfig.events，效果在 TalentEngine）----

## 现在要处理的事件（待处理的事件的第一项），没有是 {}
func event_offer() -> Dictionary:
	return pending_events[0] if pending_events else {}


## 一个事件（不给是现在选了的那个）在这个回合的定义：随回合变的数已经换好（EventDB.at_turn）；没有是 {}
func event_def(id := "") -> Dictionary:
	if id == "":
		id = event_offer().get("event", "")
	return EventDB.at_turn(config.events[id], turn) if config.events.has(id) else {}


## 办过的事件（这一局不再出）
func events_done() -> Array:
	return event_log.filter(func(entry): return entry.end == "done").map(func(entry): return entry.event)


## 选了的事件办了一步、还没办完（这时不存档：AdventureRun.is_save_point）
func event_in_progress() -> bool:
	return pending_events.size() > 0 and pending_events[0].event != "" and pending_events[0].steps > 0


## 事件回合摆出几个事件（流程调，单人是两个）：排进待处理的事件
func offer_events(ids: Array) -> Outcome:
	if ids.is_empty() or ids.any(func(id): return not config.events.has(id)):
		return Outcome.new("invalid")
	pending_events.append({"offer": ids.duplicate(), "event": "", "steps": 0})
	return Outcome.new("", [{"type": "offer", "kind": "event", "events": ids.duplicate()}])


## 选摆出来的第 index 个事件：选定时要做的马上做（魔鬼交易的代价和奖励）；不用办的（steps 是 0：魔鬼交易、精英）选了就办完。
## 已经选了的不能改
func choose_event(index: int) -> Outcome:
	var head := event_offer()
	if head.is_empty():
		return Outcome.new("empty")
	if head.event != "" or index < 0 or index >= head.offer.size():
		return Outcome.new("invalid")
	var id: String = head.offer[index]
	head.event = id
	var def := event_def()
	var events: Array = [{"type": "choose", "kind": "event", "index": index, "event": id}]
	for e in def.get("effects", []):
		events.append_array(TalentEngine.run(self, e, id))
	if def.steps == 0:
		events.append_array(_end_event("done"))
	return _done("choose_event", [index], _finish(events))


## 选了的事件第 option 个选项能不能办（界面灰不灰；还没选目标）：""（能）、empty（没有选了的事件）、invalid（没有这个选项）、
## pending_cards（这个事件摆出来的牌还没选）、no_target（一个能对它做的牌都没有）、no_gold（钱不够）、full（生命满了）
func can_event_option(option: int) -> String:
	var why := _event_ready(option)
	if why or not _event_option(option).has("act"):
		return why if why else can_event_step(option)
	if event_targets(option).size() > 0:
		return ""
	return "no_gold" if _event_aimable(option, []).size() > 0 else "no_target"


## 能不能办一步：第 option 个选项（只有一种做法的事件是 0），targets 是目标的位置（不对着牌做的是 []，熔炼这种 pair 的是两张）
func can_event_step(option: int, targets: Array = []) -> String:
	var why := _event_ready(option)
	if why:
		return why
	var def := event_def()
	var opt := _event_option(option)
	if opt.has("effects"):
		if targets:
			return "invalid"
		for e in opt.effects:
			var ready := TalentEngine.ready(self, e)
			if ready:
				return ready
		return "" if can_afford(event_price(option)) else "no_gold"
	if targets.size() != (2 if def.get("pair", false) else 1):
		return "invalid"
	for k in targets.size():
		if not targets[k] is Array or _event_aim(def, opt.act, targets[k], targets.slice(0, k)) != "":
			return "invalid"
	return "" if can_afford(event_price(option, targets)) else "no_gold"


## 选了的事件第 option 个选项现在能对哪些牌做（点选目标时亮的；钱不够的不算）：场上的（卡位从前往后）、再手牌里的，
## 装备也可以是角色身上的（[区域, 下标, EQUIP]）。chosen 是已经选了的目标（熔炼选第二张时给第一张）；pair 的选第一张时只算有伴的
func event_targets(option: int, chosen: Array = []) -> Array:
	var def := event_def()
	var pair: bool = def.get("pair", false)
	return _event_aimable(option, chosen).filter(func(at):
		var picked: Array = chosen + [at]
		if pair and chosen.is_empty():
			return _event_aimable(option, picked).any(func(other): return can_afford(event_price(option, picked + [other])))
		return can_afford(event_price(option, picked)))


## 办一步要花多少：price 写一个数是它，写 5 个是按目标（第一张）的星级；没写是 0
func event_price(option: int, targets: Array = []) -> int:
	var price = event_def().get("price", 0)
	if price is Array:
		var item := item_at(targets[0]) if targets else {}
		return int(price[CardDB.card(item.card).star - 1]) if CardDB.has(item.get("card", "")) else 0
	return int(price)


## 办一步：付钱，做这个选项的效果（不对着牌做的）或对着目标做（熔炼这种 pair 的把两张一起给 TalentEngine.act）；
## 办够了（事件的 steps）就办完
func event_step(option: int, targets: Array = []) -> Outcome:
	var why := can_event_step(option, targets)
	if why:
		return Outcome.new(why)
	var head: Dictionary = pending_events[0]
	var def := event_def()
	var opt := _event_option(option)
	var cost := event_price(option, targets)
	gold -= cost
	var events: Array = [{"type": "event_step", "event": head.event, "option": option, "at": targets.duplicate(true), "cost": cost}]
	if opt.has("effects"):
		for e in opt.effects:
			events.append_array(TalentEngine.run(self, e, head.event))
	else:
		events.append_array(TalentEngine.act(self, opt.act, targets if def.get("pair", false) else targets[0], head.event))
	head.steps += 1
	if head.steps >= def.steps:
		events.append_array(_end_event("done"))
	return _done("event_step", [option, targets], _finish(events))


## 能不能放弃或停下选了的事件：还没选（两个里必须选一个）、一步都没办又不能放弃的不行
func can_skip_event() -> String:
	var head := event_offer()
	if head.is_empty():
		return "empty"
	if head.event == "" or head.steps == 0 and not event_def().skip:
		return "invalid"
	return ""


## 放弃（一步都没办：这一次就没了，这个事件以后还能出）或停下（办过一步：算办过）
func skip_event() -> Outcome:
	var why := can_skip_event()
	if why:
		return Outcome.new(why)
	return _done("skip_event", [], _finish(_end_event("done" if pending_events[0].steps > 0 else "skip")))


## 选了的事件的选项（随回合变的数已经换好）：每项 {id, effects} 或 {id, act}；只有一种做法（act 写在事件上）的是一项 {id: 事件的 id, act}；
## 不用办的、没有选了的事件是 []
func event_options() -> Array:
	var def := event_def()
	if def.has("options"):
		return def.options
	return [{"id": def.id, "act": def.act}] if def.has("act") else []


## 选了的事件的第 option 个选项，没有是 {}
func _event_option(option: int) -> Dictionary:
	var options := event_options()
	return options[option] if option >= 0 and option < options.size() else {}


## 办一步之前的检查（不看目标、钱）：有选了的事件、有这个选项、这个事件摆出来的牌选完了
func _event_ready(option: int) -> String:
	var head := event_offer()
	if head.is_empty() or head.event == "":
		return "empty"
	if _event_option(option).is_empty():
		return "invalid"
	var id: String = head.event
	if pending_cards.any(func(o): return o.kind == "swap" and o.item == id or o.kind == "event" and o.event == id):
		return "pending_cards"
	return ""


## 第 option 个选项能对哪些牌做（不看钱）：chosen 是已经选了的目标
func _event_aimable(option: int, chosen: Array) -> Array:
	var def := event_def()
	var act: Dictionary = _event_option(option).get("act", {})
	var found := []
	if act.is_empty():
		return found
	for zone in [LINEUP, HAND]:
		for k in _zone(zone).size():
			for at in [[zone, k], [zone, k, EQUIP]]:
				if _event_aim(def, act, at, chosen) == "":
					found.append(at)
	return found


## 事件的 act 能不能对 at 做：target 的条件和效果自己的条件（_aim）；不能和 chosen 里的重复；pair 的第二张要和第一张同类型、同星级
func _event_aim(def: Dictionary, act: Dictionary, at: Array, chosen: Array) -> String:
	if at in chosen:
		return "invalid"
	var why := _aim(def.target, act, at)
	if why or chosen.is_empty():
		return why
	var first := CardDB.card(item_at(chosen[0]).card)
	var card := CardDB.card(item_at(at).card)
	return "" if card.type == first.type and card.star == first.star else "invalid"


## 现在的事件处理完了（end 是 done 或 skip）：去掉它，记进 event_log
func _end_event(end: String) -> Array:
	var head: Dictionary = pending_events.pop_front()
	event_log.append({"event": head.event, "turn": turn, "steps": head.steps, "end": end})
	return [{"type": "event_end", "event": head.event, "end": end}]


## 直接做几条事件的效果（流程调：精英赢了给的 reward；source 是事件的 id），做完天赋看一遍
func run_effects(effects: Array, source: String) -> Outcome:
	var events := []
	for e in effects:
		events.append_array(TalentEngine.run(self, e, source))
	return _finish(events)


## 调试控制台的入口：直接加金币（不触发天赋；对局记录里看得出用过）
func debug_gold(amount: int) -> Outcome:
	gold += amount
	return _done("debug_gold", [amount], Outcome.new("", [{"type": "gold", "gold": amount}]))


## 调试控制台的入口：生命加 amount，不超过上限（满了是 full；不触发天赋；对局记录里看得出用过）
func debug_life(amount: int) -> Outcome:
	if life >= max_life:
		return Outcome.new("full")
	var change := mini(amount, max_life - life)
	life += change
	return _done("debug_life", [amount], Outcome.new("", [{"type": "life", "change": change, "life": life}]))


## 调试控制台的入口：指定下一个事件的回合摆出的两个里有 id（办过的也行；对局记录里看得出用过）
func debug_event(id: String) -> Outcome:
	if not config.events.has(id):
		return Outcome.new("unknown")
	next_event = id
	return _done("debug_event", [id], Outcome.new())


## 调试控制台的入口：拿一张牌（角色、装备、衍生卡，觉醒的也行）：走平常拿到一张牌的那一套（放进手牌末尾、凑够三张合成、天赋看一遍），
## 只是牌库里有就从牌库拿、没有就凭空给（牌库的数不变成负的）；对局记录里看得出用过
func debug_card(id: String) -> Outcome:
	if not CardDB.has(id):
		return Outcome.new("unknown")
	return _done("debug_card", [id], _finish(_gain(id, false)))


## 调试控制台的入口：直接拿一张效果牌（不触发天赋；对局记录里看得出用过）
func debug_item(id: String) -> Outcome:
	if not ItemDB.has(id):
		return Outcome.new("unknown")
	return _done("debug_item", [id], Outcome.new("", _gain(id)))


## 调试控制台的入口：拿一条指定的天赋，来源记成调试（debug，是额外的天赋）；不管品质和这一次能不能出，要还在天赋池里（已经有了、正摆着、
## 删掉了的拿不到：unavailable）；拿到时的效果照做；对局记录里看得出用过
func debug_talent(id: String) -> Outcome:
	if not config.talents.has(id):
		return Outcome.new("unknown")
	if talent_pool.left(id) <= 0:
		return Outcome.new("unavailable")
	talent_pool.take(id)
	return _done("debug_talent", [id], _finish(TalentEngine.take(self, id, talent_picks(), {"kind": "debug", "id": ""})))


## 调试控制台的入口：指定下一次天赋（next_talent，下一次摆天赋时第一张是它）；已经有了、删掉了的不行（unavailable）；对局记录里看得出用过
func debug_next_talent(id: String) -> Outcome:
	if not config.talents.has(id):
		return Outcome.new("unknown")
	if not can_get_talent(id):
		return Outcome.new("unavailable")
	next_talent = id
	return _done("debug_next_talent", [id], Outcome.new())


## 这条天赋这一局还能不能拿到：没有拿到过、没有删掉（正摆着的也算能）
func can_get_talent(id: String) -> bool:
	return not talents.any(func(entry): return entry.id == id) and talent_pool.removed.get(id, 0) == 0


## 天赋里的一项是不是自己选的（占天赋的座：来源是空的）；有来源的（别的天赋给的、事件给的、调试控制台拿的）是"额外的天赋"
static func picked_talent(entry: Dictionary) -> bool:
	return entry.source.is_empty()


## 选了的天赋一共几颗星（银 1、金 2、彩 3；额外的天赋不算），对手的补偿用
func talent_stars() -> int:
	var stars := 0
	for entry in talents:
		if picked_talent(entry):
			stars += int(config.talents[entry.id].quality)
	return stars


## 自己选了几次天赋（额外的天赋不算）
func talent_picks() -> int:
	return talents.filter(picked_talent).size()


## 打完一场之后玩家身上发生的事（3.7）：result 是 win、draw、loss；财富的金币入账，扣 life_loss 点生命（不低于 0）。
## 给多少、扣多少由流程定（冒险模式输了扣 1，以后多人按公式）；以后"赢了 / 输了"的天赋也从这里触发
func after_battle(result: String, fortune: int, life_loss: int) -> Outcome:
	var events: Array = [{"type": "result", "result": result}]
	if fortune > 0:
		gold += fortune
		events.append({"type": "fortune", "gold": fortune})
	if life_loss > 0:
		life = maxi(life - life_loss, 0)
		events.append({"type": "life", "change": -life_loss, "life": life})
	return _finish(events)


# ---- 存和读（3.5）----

## 全部状态（含牌库和玩家的随机数、按玩家存的数），可以直接写成 JSON。设定（RunConfig）不在里面，读的时候另给；
## 天赋一直生效的（改数的条目、金币的下限、不能做的操作）不在里面，读的时候按设定里的天赋现算
func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"turn": turn,
		"gold": gold,
		"xp": xp,
		"level": level,
		"economy": economy.duplicate(true),
		"debt": debt,
		"pool": pool.to_dict(),
		"shop": shop.duplicate(),
		"shop_stock": shop_stock.duplicate(),
		"locked": locked,
		"free_refreshes": free_refreshes,
		"hand": hand.duplicate(true),
		"lineup": lineup_slots.duplicate(true),
		"life": life,
		"max_life": max_life,
		"pending_talents": pending_talents.duplicate(true),
		"pending_cards": pending_cards.duplicate(true),
		"pending_events": pending_events.duplicate(true),
		"event_log": event_log.duplicate(true),
		"next_event": next_event,
		"next_talent": next_talent,
		"talents": talents.duplicate(true),
		"talent_pool": talent_pool.to_dict(),
		"talent_order": talent_order.duplicate(),
		"rng": {"seed": str(rng.seed), "state": str(rng.state)},
	}


## 从 to_dict 的结果恢复（经过 JSON 的也行）；读回来接着操作，结果和没存过的一样。版本要是 VERSION（旧的由 RunSave 挡掉），
## 里面的卡、天赋、效果牌都要认得（unknown，同样由 RunSave 挡掉）；只是数值变了的照读
static func from_dict(data: Dictionary, run_config: RunConfig) -> RunState:
	var state := RunState.new(run_config)
	state.turn = int(data.turn)
	state.gold = int(data.gold)
	state.xp = int(data.xp)
	state.level = int(data.level)
	state.economy = data.economy.duplicate(true)
	state.debt = data.debt
	state.pool = CardPool.from_dict(data.pool)
	state.shop = data.shop.duplicate()
	state.shop_stock = data.shop_stock.map(func(n): return int(n))
	state.locked = data.locked
	state.free_refreshes = int(data.free_refreshes)
	state.hand = _ints(data.hand)
	state.lineup_slots = _ints(data.lineup)
	state.life = int(data.life)
	state.max_life = int(data.max_life)
	state.pending_talents = data.pending_talents.duplicate(true)
	for entry in state.pending_talents:
		for key in ["stage", "quality"]:
			entry[key] = int(entry[key])
	state.pending_cards = data.pending_cards.duplicate(true)
	for entry in state.pending_cards:
		if entry.has("gain"):
			entry.gain = int(entry.gain)
	state.pending_events = _ints(data.pending_events)
	state.event_log = _ints(data.event_log)
	state.next_event = data.next_event
	state.next_talent = data.next_talent
	for raw in data.talents:
		var entry: Dictionary = raw.duplicate(true)
		for key in ["turn", "stage", "stored"]:
			entry[key] = int(entry[key])
		# 天赋的效果条数在新版本里变了：计数按现在的条数补 0 或截掉
		var effects: int = run_config.talents[entry.id].effects.size()
		for key in ["counts", "fired"]:
			var counts: Array = entry[key].map(func(n): return int(n))
			counts.resize(mini(counts.size(), effects))
			while counts.size() < effects:
				counts.append(0)
			entry[key] = counts
		state.talents.append(entry)
	state.talent_pool = CardPool.from_dict(data.talent_pool)
	state.talent_order = data.talent_order.map(func(q): return int(q))
	state.rng.seed = str(data.rng.seed).to_int()
	state.rng.state = str(data.rng.state).to_int()
	TalentEngine.rebuild(state)
	return state


## 存档（to_dict 的结果）里认不得的 id：牌库、商店、手牌、队列、待选的牌里的卡和效果牌，记住的牌，
## 选了的、待选的、天赋池里的天赋（talents 是现在的天赋定义，单人的是 TalentDB.solo()），牌上认不得的标签（写它的 kind），
## 待处理的、处理过的事件（events 是现在的事件定义）。读档的宽松规则：有认不得的这一局作废
static func unknown(data: Dictionary, talents: Dictionary, events: Dictionary) -> Array:
	var cards: Array = data.pool.counts.keys() + data.pool.removed.keys() + data.shop.filter(func(id): return id != "")
	var talent_ids: Array = data.talent_pool.counts.keys() + data.talent_pool.removed.keys()
	var found := []
	var tags := []
	for item in data.hand:
		if not CardDB.has(item.card) and not ItemDB.has(item.card):
			found.append(item.card)
		if equip_id(item) != "":
			cards.append(equip_id(item))
	for unit in data.lineup:
		if unit:
			cards.append_array([unit.card] + ([equip_id(unit)] if equip_id(unit) != "" else []))
	for item in data.hand + data.lineup:
		if item:
			tags.append_array(item.get("tags", []) + item.get("equip", {}).get("tags", []))
	found.append_array(tags.filter(func(tag): return not CardTags.known(tag)).map(func(tag): return str(tag.get("kind", "")) if tag is Dictionary else str(tag)))
	var event_ids := []
	for offer in data.pending_cards:
		cards.append_array(offer.cards)
		if offer.kind == "pack" and not ItemDB.has(offer.item) or offer.kind == "swap" and not (ItemDB.has(offer.item) or events.has(offer.item)):
			found.append(offer.item)
		elif offer.kind == "pick":
			talent_ids.append(offer.talent)
		elif offer.kind == "event":
			event_ids.append(offer.event)
	for offer in data.pending_events:
		event_ids.append_array(offer.offer + ([offer.event] if offer.event != "" else []))
	for entry in data.event_log:
		event_ids.append(entry.event)
	for entry in data.talents:
		if entry.source.get("kind") == "event":
			event_ids.append(entry.source.id)
	if data.next_event != "":
		event_ids.append(data.next_event)
	found.append_array(event_ids.filter(func(id): return not events.has(id)))
	for offer in data.pending_talents:
		for slot in offer.slots:
			talent_ids.append_array(slot)
	if data.next_talent != "":
		talent_ids.append(data.next_talent)
	for entry in data.talents:
		talent_ids.append(entry.id)
		if entry.source.get("kind") == "talent":
			talent_ids.append(entry.source.id)
		if entry.kept != "":
			cards.append(entry.kept)
	found.append_array(cards.filter(func(id): return not CardDB.has(id)))
	found.append_array(talent_ids.filter(func(id): return not talents.has(id)))
	return found


# ---- 内部 ----

## 经过 JSON 的整数（读回来是小数）变回整数：牌的标签里的数
static func _ints(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(_ints)
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _ints(value[key])
		return out
	return value


func _zone(zone: String) -> Array:
	match zone:
		HAND:
			return hand
		LINEUP:
			return lineup_slots
	return shop


## 一项是什么：character、equipment，效果牌和认不出的是 ""
func _kind(item: Dictionary) -> String:
	var id = item.get("card")
	return CardDB.card(id).type if id is String and CardDB.has(id) else ""


## 一张牌在牌库里算几张：觉醒的 3 张，别的 1 张
func _copies(id: String) -> int:
	return AWAKENED_COPIES if CardDB.is_awakened(id) else 1


## 一张牌在牌库里占几张（拿出、放回时）：同 _copies；衍生卡、效果牌不进牌库是 0
func _pooled(id: String) -> int:
	return 0 if CardDB.is_derived(id) or ItemDB.has(id) else _copies(id)


## 商店换一批：先把剩下的放回牌库，再一格一格抽（每格先按等级的概率定星级，没牌的星级去掉、其余按比例放大；
## 再从这个星级、这个类型还剩的牌里按剩余张数抽一张拿出牌库）。都没牌那一格才空着。
## only 大于 0 时只出这个星级（天赋"刷新一次商店，都是 5★"），这个星级没牌的格子空着
func _refill(only := 0) -> void:
	for id in shop:
		if id != "":
			pool.put(id)
	shop = []
	var odds := shop_odds()
	for type in CardDB.TYPES:
		for i in int(economy.shop[type]):
			var star := only if only > 0 else pool.draw_table(odds, func(s): return pool.has_any(CardPool.card_filter({"type": type, "star": s + 1}))) + 1
			var id := pool.draw(CardPool.card_filter({"type": type, "star": star})) if star > 0 else ""
			if id != "":
				pool.take(id)
			shop.append(id)
	shop_stock = shop.map(func(id): return pool.left(id) + shop.count(id) if id != "" else 0)


## 得到经验，够了自动升级（可以连升几级）
func _gain_xp(amount: int) -> Array:
	if amount <= 0:
		return []
	xp += amount
	return [{"type": "xp", "amount": amount}] + _xp_levels()


## 经验够了就自动升级（可以连升几级）；满级时经验清零
func _xp_levels() -> Array:
	var events := []
	while level < MAX_LEVEL and xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		events.append({"type": "level_up", "level": level, "source": "xp", "cost": 0})
	if level >= MAX_LEVEL:
		xp = 0
	return events


## 每回合开始时（docs/plans/target-items.md 第 5 节）：场上（解锁了的卡位）的角色合并之后的特殊技能里有
## "每回合开始时，携带的角色战斗力永久 +N"（CardDB.GROW，成长装备）的，角色自己加一条战斗力 +N 的标签，
## 来源是带着这个特殊技能的那张牌（同一来源的加次数）。按合并之后的算：装备盖掉了它就不加，以后别的牌带它也加；
## 手牌里的（带着它的角色、单独的成长装备）不加。加的是角色的：卸下装备、换人之后留在原来的角色身上
func _grow() -> Array:
	var events := []
	for i in slots():
		var unit: Dictionary = lineup_slots[i]
		if unit.is_empty():
			continue
		var tags := tags_at([LINEUP, i])
		var merged := CardDB.combine(unit.card, equip_id(unit), tags.card, tags.equip)
		if merged.special_skills.has(CardDB.GROW):
			events.append(_add_tag([LINEUP, i], {"kind": "strength", "amount": merged.special_skills[CardDB.GROW].amount, "source": merged.special_source}))
	return events


## 给 at 的牌打上一条标签（同一来源同样的一条加次数，CardTags.add）：返回这件事 tag（天赋、效果牌、成长共用）
func _add_tag(at: Array, tag: Dictionary) -> Dictionary:
	var item := item_at(at)
	CardTags.add(item.tags, tag)
	return {"type": "tag", "at": at, "card": item.card, "tag": tag.duplicate()}


## 一项现在在哪（同一个字典，不是一样的内容）：[区域, 下标]；不在场上、手牌里是 []
func position_of(item: Dictionary) -> Array:
	for zone in [LINEUP, HAND]:
		var list := _zone(zone)
		for k in list.size():
			if is_same(list[k], item):
				return [zone, k]
	return []


## 拿到一张牌（gain 的里面，不触发天赋）：效果牌直接放进手牌末尾；卡牌从牌库拿出（觉醒 3 张），放进手牌末尾，检查合成。
## owe 为假时（调试控制台凭空给）牌库里有几张拿几张、不欠着
func _gain(id: String, owe := true) -> Array:
	if ItemDB.has(id):
		hand.append(new_item(id))
		return [{"type": "gain", "card": id, "to": [HAND, hand.size() - 1]}]
	if not CardDB.has(id):
		return []
	var base := CardDB.base_id(id)
	pool.take(base, _pooled(id) if owe else mini(_pooled(id), pool.left(base)))
	hand.append(new_item(id))
	var events: Array = [{"type": "gain", "card": id, "to": [HAND, hand.size() - 1]}]
	events.append_array(_merge())
	return events


## 把一张牌从手牌或场上拿走（标签跟着没了），按去向放回牌库或这一局移除（觉醒的 3 张）；带着的装备（带着自己的标签）留在手牌：
## 原来在手牌的放在原处，在场上的放在手牌末尾。at 是角色身上的装备（[区域, 下标, EQUIP]）时只拿走那件装备，角色留着
func _lose(at: Array, to: String) -> Array:
	var item := item_at(at)
	var events: Array = [{"type": "lose", "card": item.card, "from": at, "to": to}]
	pool.put(CardDB.base_id(item.card), _pooled(item.card), to)
	if at.size() > 2:
		item_at(at.slice(0, 2)).equip = {}
		return events
	var spare: Dictionary = item.get("equip", {})
	if at[0] == LINEUP:
		lineup_slots[at[1]] = {}
		if spare:
			hand.append(spare)
			events.append({"type": "unequip", "card": spare.card, "from": at, "to": [HAND, hand.size() - 1]})
	else:
		hand.remove_at(at[1])
		if spare:
			hand.insert(at[1], spare)
			events.append({"type": "unequip", "card": spare.card, "from": at, "to": [HAND, at[1]]})
	return events


## 放进手牌时的位置：0 到 last 之间照给的，超出范围放在末尾（last）
func _hand_slot(i: int, last: int) -> int:
	return i if i >= 0 and i <= last else last


## 把已经拿起来的 item（从 from 来）放到 to；被换下来的牌放回手牌的 back。从商店、待选的牌来的是新拿到的（gain）
func _place(item: Dictionary, from: Array, to: Array, back: int) -> Array:
	var events := []
	var fresh: bool = from[0] in [SHOP, PENDING]
	if to[0] == HAND:
		var at := _hand_slot(to[1], hand.size())
		var equip: Dictionary = item.get("equip", {})
		if equip:
			item.equip = {}
		hand.insert(at, item)
		if fresh:
			events.append({"type": "gain", "card": item.card, "to": [HAND, at]})
		else:
			events.append({"type": "move", "card": item.get("card", ""), "from": from, "to": [HAND, at]})
		if equip:
			hand.insert(at + 1, equip)
			events.append({"type": "unequip", "card": equip.card, "from": from, "to": [HAND, at + 1]})
		return events
	var k: int = to[1]
	var target: Dictionary = lineup_slots[k]
	if fresh:
		events.append({"type": "gain", "card": item.card, "to": to})
	if _kind(item) == "equipment":
		var old: Dictionary = target.equip
		target.equip = item
		events.append({"type": "equip", "card": item.card, "from": from, "at": to})
		if old:
			hand.insert(back, old)
			events.append({"type": "unequip", "card": old.card, "from": to, "to": [HAND, back]})
		return events
	lineup_slots[k] = item
	if not fresh:
		events.append({"type": "move", "card": item.card, "from": from, "to": to})
	if target.is_empty():
		return events
	if from[0] == LINEUP:
		lineup_slots[from[1]] = target
		events.append({"type": "move", "card": target.card, "from": to, "to": from})
	else:
		hand.insert(back, target)
		events.append({"type": "move", "card": target.card, "from": to, "to": [HAND, back]})
	return events


## 三张合成（docs/plans/shop-build-ui.md 5.1）：场上加手牌有三张相同的普通角色（带不带装备都算）就合成一张觉醒的，
## 落在场上最靠前那张的位置，场上没有就在手牌里最靠前那张的位置；保留落点那张的装备，另外两张的装备（带着自己的标签）回手牌末尾；
## 落点那张留着自己的标签，另外两张的接在后面；另外两张原来的位置空出来（场上的不往前补，手牌的去掉）。觉醒的牌、装备不合成；不动牌库
func _merge() -> Array:
	var events := []
	var places := _triple()
	while places:
		var landing: Array = places[0]
		var others: Array = places.slice(1)
		var id: String = item_at(landing).card
		var spares := []
		var tags := []
		for at in others:
			var other := item_at(at)
			tags.append_array(other.tags)
			if other.equip:
				spares.append([other.equip, at])
		var from_hand: Array = others.filter(func(at): return at[0] == HAND).map(func(at): return at[1])
		from_hand.sort()
		from_hand.reverse()
		for i in from_hand:
			hand.remove_at(i)
		for at in others:
			if at[0] == LINEUP:
				lineup_slots[at[1]] = {}
		var merged: Dictionary = item_at(landing)  # 手牌里的落点在另外两张前面，去掉它们不影响下标
		merged.card = CardDB.awakened_id(id)
		merged.tags.append_array(tags)
		events.append({"type": "awaken", "card": merged.card, "at": landing, "from": others})
		for spare in spares:
			hand.append(spare[0])
			events.append({"type": "unequip", "card": spare[0].card, "from": spare[1], "to": [HAND, hand.size() - 1]})
		places = _triple()
	return events


## 凑够三张的普通角色的位置（场上从前到后、再手牌从前到后，取前三张；被置换、等着选的不算），没有是 []
func _triple() -> Array:
	var found := {}
	for zone in [LINEUP, HAND]:
		var list := _zone(zone)
		for i in list.size():
			var item: Dictionary = list[i]
			if _kind(item) == "character" and not CardDB.is_awakened(item.card) and CardDB.awakened_id(item.card) != "" \
					and not item.get(SWAPPING, false):
				if not found.has(item.card):
					found[item.card] = []
				found[item.card].append([zone, i])
				if found[item.card].size() == 3:
					return found[item.card]
	return []


## 把这几个区域里的角色和装备（含角色带的）都按原价卖出，牌回牌库；效果牌留着。从后往前卖，手牌的下标按卖的时候算
## （清仓、天赋的"全部按原价卖出"）
func _sell_at_cost(zones: Array) -> Array:
	var events := []
	for zone in zones:
		var list := _zone(zone)
		for i in range(list.size() - 1, -1, -1):
			var item: Dictionary = list[i]
			if _kind(item) == "" or item.get(SWAPPING, false):
				continue
			for id in [item.card, equip_id(item)]:
				if id == "":
					continue
				var price := cost_price(id)
				gold += price
				pool.put(CardDB.base_id(id), _pooled(id))
				events.append({"type": "sell", "card": id, "from": [zone, i], "price": price})
			if zone == LINEUP:
				lineup_slots[i] = {}
			else:
				hand.remove_at(i)
	return events


# ---- 天赋（3.9，效果在 TalentEngine）----

## 一个操作做完：天赋看一遍发生了什么，再返回
func _finish(events: Array) -> Outcome:
	return Outcome.new("", TalentEngine.react(self, events))


## 玩家的一个操作（PLAYER_OPS）做完：做成了就告诉 on_op，原样返回
func _done(op: String, args: Array, out: Outcome) -> Outcome:
	if out.ok() and on_op.is_valid():
		on_op.call(op, args, out.events)
	return out

