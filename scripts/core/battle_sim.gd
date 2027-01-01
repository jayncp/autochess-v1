class_name BattleSim
extends RefCounted
## 纯逻辑战斗核心：给定双方阵容，一次算完整场战斗，返回结果和事件日志。不依赖场景节点。
## 规则见 docs/design/battle-rules.md。
## 用法：BattleSim.simulate([[角色 id, 装备 id], ...], [...])，结果里的 wealth 是双方各得的财富。
## 每个单位后面还可以给角色、装备各自的加成的标签：[角色 id, 装备 id, 角色的标签, 装备的标签]（CardTags，冒险模式的阵容带着），
## 建单位时照 CardDB.combine 算好；规则和事件日志不变，不带标签的和原来一样（Rust 版不认标签）
##
## 事件日志（单位用"座位-初始序号"标识，如 "1-0"）：
## - start：version，p1/p2 为双方单位的初始属性（uid、card_id、equip_id、strength、timings、base_skills、special_skills、
##   special_source（特殊技能来自哪张卡））
## - pre_battle：units 为战前这一步的双方单位（没有则为 ""），actors 为其中在战前触发的单位
## - enter：units 为执行入场的交战位
## - engage：units 为双方交战位，actors 为其中在交战时触发的单位
##   （"触发"指时机是它，或者带这个时机的特殊技能）
## - round：多一轮，这个时点的第 round 轮（从 2 起）开始。units 为这一轮重走的单位，sources 为各自这一轮来自哪个单位的特殊技能
##   （带来两轮的持有者在第 2、3 轮都是来源）
## - special：特殊技能的一步里的一个技能（如神佑、唤醒）。skill 为技能，effects 为效果
## - beat：一拍。skill 为技能，actors 为这一拍实际结算这个技能的单位（按结算的先后，双方都在里面；没有对象的支援也算），
##   effects 为这一拍的全部效果（含被动的效果）；woken 为真表示是被唤醒那一组的拍。这一组都没有效果的拍不记
## - clash：attacks 为双方攻击值（各自的战斗力），effects 为双方受到的伤害（第 k 个打在第 k+1 方的交战位上；
##   致命的一下见下面的 lethal，对方的致命被免疫致命挡掉、按普通对撞算的一下带 immune）
## - assist：协战，同一位置的双方持有者一个事件，从第 2 位往后。effects 为伤害
## - backlash：effects 为反噬伤害
## - death：units 为阵亡单位
## - end：winner（1/2 = 该方胜，3 = 平局），reason（wipe = 全灭，no_death = 连续无人阵亡）
## 效果：buff {source, unit, skill（基础技能，或描述型特殊技能的 id，如 on_trigger_gain）, amount, strength}；
##       damage {unit, by（造成伤害的单位：腐蚀、湮灭是发动者，交战是对方交战位，反噬是自己，被动造成的是持有者）,
##              source（clash/corrode/annihilate/assist/backlash，或造成伤害的特殊技能的 id，如 on_trigger_damage）, amount, sturdy,
##              shelter（是否被庇护挡下）, dealt, strength,
##              有结算加成（on_resolve_bonus）时还有 boosts（加成来自哪些单位）；减半生效时有 halved；
##              免疫致命挡掉了致命时带 immune：致命伤害（execute）是 0 点，对撞是按普通对撞算的伤害；
##              致命的一下（对撞的致命、致命伤害，kill）带 lethal，amount、sturdy、dealt 都是 0、strength 不变，
##              没被庇护挡下就是击杀，带 killed：之后 strength 照常记加减，规则按负无穷算，判死时一定阵亡}；
##       wealth {source, unit, amount}（财富：带时机的特殊技能，不改战力，数值记进结果的 wealth）；awaken {source, unit}（unit 是被唤醒的单位）；
##       grant {source, unit, skill, amount, value}（获得技能或词条，value 是获得后的数值，如神佑给的庇护层数；致命这类没有数值的是 null）；
##       copy {source, unit, from, skills}（unit 额外获得一份 from 的基础技能，skills 是获得之后 unit 的基础技能；获得两份时也只有一个效果）；
##       clear {source, unit, skills}（清除了哪些基础技能）；
##       raise {source, unit, skill, amount, value}（基础技能的数值 +amount，value 是之后的数值）。
##       strength 是结算后的战力。多一次多出来的结算，效果上带 again（第几次多结算，从 1 起）和 again_by（来自哪个单位；
##       带来两次的持有者，两次的 again_by 都是它）。
##       拍里被动的效果（结算时、触发时、触发后，含听对方的八咫镜）带 holder（谁的被动）和 trigger（跟着哪个单位的结算或触发，
##       在这一拍的 actors 里）；没有这两个字段的是 actors 自己的技能。被动的 id 在 buff 的 skill、damage 的 source 上，
##       拍里的 raise 都是触发后改数值（on_trigger_raise）。
##       "己方角色触发〈时机〉时，己方全体战斗力 +N"（on_timing_gain_all）不放进拍里：单独一个 special 事件（skill 是它），
##       跟在触发它的那一步（special）或那一拍（beat；没有效果、没记下的拍也一样跟在那个位置）后面，buff 带 holder 和 trigger

## 事件日志的版本，规则或事件格式变化时加一，供以后的重播判断版本是否一致
const VERSION := 18
## 平局：连续多少次交战无人阵亡
const NO_DEATH_ENGAGES := 20
## 一个时点里特殊技能的步骤（battle-rules.md 4.1）：记 → 增 → 删 → 改 → 加 → 减 → 醒 → 财，之后才是基础技能。
## 每一步列出属于它的带时机的特殊技能，双方同时结算；被动不占步骤，挂在事件上
## （_on_resolve、_on_trigger（含触发时造成的伤害）、_after_trigger、_hit、resolve_beats 里的多一次、resolve_timing 里的多一轮、
## damage 里的减半）
## "记"这一步只读取场面（record_special），后面的步骤按记录结算，所以记下的效果也列在它生效的那一步里
const STEPS := {
	"record": ["copy_skills", "gain_skill_sum", "damage_half_strength", "execute"],
	"grant": ["bless", "grant", "copy_skills"],
	"clear": ["clear_skills"],
	"raise": ["raise_skills"],
	"gain": ["gain_skill_sum"],
	"damage": ["damage_half_strength", "damage_targets", "execute"],
	"awaken": ["awaken"],
	"wealth": ["wealth"],
}
## 按方记下持有者的特殊技能：被动（不带时机的描述型特殊技能，挂在事件上）和协战
const INDEXED := ["on_trigger_gain", "on_trigger_boost", "on_trigger_damage", "on_trigger_raise", "on_resolve_gain",
	"on_resolve_bonus", "on_enemy_resolve_gain_all", "on_timing_gain_all", "extra_resolve", "extra_round", "assist"]


class Unit:
	var uid: String  ## 座位-初始序号，如 "1-0"
	var side: int
	var index: int  ## 初始序号：开战时在第几位（从 0 数）
	var card_id: String
	var equip_id: String
	var strength: int
	var timings: Array
	var base_skills: Dictionary
	var special_skills: Dictionary
	var special_source: String
	## 在哪些时机触发：自己的时机，加上带时机的特殊技能的时机
	var acting_timings: Array
	## 带时机的特殊技能的 id（没有的跳过特殊技能的各步）
	var timed_specials := {}
	## 千机之匣：战斗力和基础技能在合并装备时已经翻倍；战斗中获得、被加的基础技能数值也 ×2（获得的战斗力不翻倍）
	var doubled := false
	var done_pre_battle := false
	var done_entering := false
	## 被致命击杀（kill）：这个时点剩下的步骤里照常行动，规则读到的战斗力是负无穷（rule_strength），判死时一定阵亡
	var killed := false

	func _init(side_: int, index_: int, card_id_: String, equip_id_: String, tags: Array, equip_tags: Array) -> void:
		uid = "%d-%d" % [side_, index_]
		side = side_
		index = index_
		card_id = card_id_
		equip_id = equip_id_
		var stats := CardDB.combine(card_id, equip_id, tags, equip_tags)
		strength = stats.strength
		timings = stats.timings
		base_skills = stats.base_skills
		special_skills = stats.special_skills
		special_source = stats.special_source
		acting_timings = timings.duplicate()
		for params in special_skills.values():
			if params is Dictionary and params.has("timings"):
				acting_timings.append_array(params.timings)
		for skill in special_skills:
			if special_skills[skill] is Dictionary and special_skills[skill].has("timings"):
				timed_specials[skill] = true
		doubled = special_skills.has("double_skills")

	func acts_at(timing: String) -> bool:
		return timing in acting_timings

	## 判死时会不会阵亡：战斗力 ≤0，或者被击杀了
	func dying() -> bool:
		return killed or strength <= 0

	## 规则里读到的战斗力（致命伤害比较双方、沼泽之王读对方、协战的伤害，以后新加的也用它）：
	## 被击杀的是负无穷，之后加的战斗力照常记在 strength 上，但改变不了这一点（battle-rules.md 第 5 节）
	func rule_strength() -> float:
		return -INF if killed else float(strength)

	## 规则读到的战斗力，负的（含被击杀的负无穷）按 0：协战的伤害、沼泽之王读的对方战斗力
	func rule_strength_nonneg() -> int:
		return 0 if killed else maxi(0, strength)

	func describe() -> Dictionary:
		return {"uid": uid, "card_id": card_id, "equip_id": equip_id, "strength": strength, "timings": timings,
			"base_skills": base_skills.duplicate(), "special_skills": special_skills.duplicate(), "special_source": special_source}


## 双方队列：side -> [Unit]，第 0 个是交战位
var fields := {1: [], 2: []}
var events: Array = []
## 0 = 未结束，1/2 = 该方胜，3 = 平局
var winner := 0
## 双方各得的财富：side -> 数值
var wealth := {1: 0, 2: 0}
var _no_death_engages := 0
## 双方被动和协战的持有者：side -> {特殊技能 id: [Unit]}，按队列顺序；判死后更新
var _holders := {1: {}, 2: {}}
## 这一轮"记"下的场面："uid/特殊技能 id" -> 记录
var _records := {}
## 正在结算的时点，不在时点里（对撞、协战、反噬）是 ""
var _timing := ""
## 这一轮已经"触发〈时机〉"过的单位（on_timing_gain_all：一个单位一轮只算一次，battle-rules.md 4.4）；每一轮开始时清空
var _acted := {}


func _init(p1: Array, p2: Array) -> void:
	for side in [1, 2]:
		var lineup: Array = p1 if side == 1 else p2
		for i in lineup.size():
			var unit: Array = lineup[i]
			fields[side].append(Unit.new(side, i, unit[0], unit[1], unit[2] if unit.size() > 2 else [], unit[3] if unit.size() > 3 else []))
		_index_holders(side)


## 算完整场战斗，返回 {winner, p1, p2, wealth, events}；p1/p2 是双方幸存单位的战力，wealth 是双方各得的财富 [P1, P2]
static func simulate(p1: Array, p2: Array) -> Dictionary:
	var sim := BattleSim.new(p1, p2)
	sim.run()
	return {
		"winner": sim.winner,
		"p1": sim.fields[1].map(func(u): return u.strength),
		"p2": sim.fields[2].map(func(u): return u.strength),
		"wealth": [sim.wealth[1], sim.wealth[2]],
		"events": sim.events,
	}


func run() -> void:
	events.append({"type": "start", "version": VERSION,
		"p1": fields[1].map(func(u): return u.describe()), "p2": fields[2].map(func(u): return u.describe())})
	pre_battle_phase()
	if winner == 0:
		main_phase()


## 战前阶段：第 k 步取双方各自第 k 个未执行过的单位，在战前触发的按 resolve_timing 结算，之后判死
func pre_battle_phase() -> void:
	while not check_winner():
		var pair := []
		for side in [1, 2]:
			var unit = null
			for u in fields[side]:
				if not u.done_pre_battle:
					unit = u
					u.done_pre_battle = true
					break
			pair.append(unit)
		if pair[0] == null and pair[1] == null:
			return
		var actors := pair.filter(func(u): return u != null and u.acts_at("pre_battle"))
		events.append({"type": "pre_battle", "units": pair.map(func(u): return u.uid if u else ""),
			"actors": actors.map(func(u): return u.uid)})
		resolve_timing(actors, "pre_battle")
		settle_death()


## 主循环：有未触发的入场就先入场，否则交战；每步之后判死。
## 有人阵亡则"无人阵亡"计数清零，否则每次交战加一（入场不算）
func main_phase() -> void:
	while not check_winner():
		var engaged := false
		if not entering_step():
			engage_step()
			engaged = true
		if settle_death():
			_no_death_engages = 0
		elif engaged:
			_no_death_engages += 1


## 双方交战位里在入场时触发、还没入场的单位执行入场；都没有则返回 false
func entering_step() -> bool:
	var actors := []
	for side in [1, 2]:
		var front: Unit = fields[side][0]
		if front.acts_at("on_enter") and not front.done_entering:
			front.done_entering = true
			actors.append(front)
	if actors.is_empty():
		return false
	events.append({"type": "enter", "units": actors.map(func(u): return u.uid)})
	resolve_timing(actors, "on_enter")
	return true


## 交战：在交战时触发的交战位按 resolve_timing 结算；双方都活着则对撞，再结算反噬
func engage_step() -> void:
	var fronts: Array = [fields[1][0], fields[2][0]]
	var actors := fronts.filter(func(u): return u.acts_at("on_engage"))
	events.append({"type": "engage", "units": fronts.map(func(u): return u.uid), "actors": actors.map(func(u): return u.uid)})
	resolve_timing(actors, "on_engage")
	if fronts[0].dying() or fronts[1].dying():
		return
	# 致命：没被庇护挡下就击杀对方；对方免疫致命时按普通对撞算。攻击值在双方受到伤害之前取
	var attacks: Array = fronts.map(func(u): return u.strength)
	var effects := []
	for k in 2:
		var attacker: Unit = fronts[1 - k]
		var lethal: bool = attacker.special_skills.has("lethal")
		var immune: bool = fronts[k].special_skills.has("immune_lethal")
		if lethal and not immune:
			effects.append(kill(fronts[k], "clash", attacker))
			continue
		var hit := damage(fronts[k], attacks[1 - k], "clash", attacker)
		if lethal:
			hit.immune = true
		effects.append(hit)
	events.append({"type": "clash", "attacks": attacks, "effects": effects})
	if _holders[1].has("assist") or _holders[2].has("assist"):
		assist(fronts)
	var backlash := []
	for u in fronts:
		if u.special_skills.has("backlash"):
			backlash.append(damage(u, u.special_skills.backlash, "backlash", u))
	if not backlash.is_empty():
		events.append({"type": "backlash", "effects": backlash})


## 协战：对撞之后，双方第 2 位起从前往后，同一位置上双方同时；对方交战位受到持有者战斗力一半（四舍五入）的伤害
## （持有者战斗力 ≤0 也照常，伤害不大于 0 就是 0）。持有者在交战位时不生效
func assist(fronts: Array) -> void:
	for k in range(1, maxi(fields[1].size(), fields[2].size())):
		var effects := []
		for side in [1, 2]:
			var line: Array = fields[side]
			if k < line.size() and line[k].special_skills.has("assist"):
				effects.append(damage(fronts[2 - side], roundi(line[k].rule_strength_nonneg() / 2.0), "assist", line[k]))
		if not effects.is_empty():
			events.append({"type": "assist", "effects": effects})


## 一个时间节点（docs/design/battle-rules.md 4.1）：一轮从上到下是
## 特殊技能的各步 → 被唤醒的单位结算基础技能 → 原本在这个时机触发的单位结算基础技能。
## 每组都按拍结算，每拍双方同时，拍的顺序就是 CardDB.BASE_SKILLS。中途不判死。
## 多一轮：有多一轮的单位把整轮再走一遍（来源相加），别的单位等着；第 2 轮起先记一个 round 事件。
## 每一轮里 group 的单位第一次结算东西（带这个时机的特殊技能的那一步，或基础技能的那一拍）算"触发〈时机〉"（_on_act）；
## 被唤醒的那一组结算的不是它自己的时机，不算
func resolve_timing(actors: Array, timing: String) -> void:
	_timing = timing
	var extra := {}  # 单位 -> 多出来的每一轮来自哪个持有者
	var rounds := 1
	if _holders[1].has("extra_round") or _holders[2].has("extra_round"):
		for u in actors:
			extra[u] = _extra_rounds(u, timing)
			rounds = maxi(rounds, extra[u].size() + 1)
	for r in rounds:
		var group := actors
		if r > 0:
			group = actors.filter(func(u): return extra[u].size() >= r)
			events.append({"type": "round", "round": r + 1, "units": group.map(func(u): return u.uid),
				"sources": group.map(func(u): return extra[u][r - 1].uid)})
		_acted = {}
		resolve_beats(special_steps(group, timing), true)
		resolve_beats(group.filter(func(u): return timing in u.timings), false)
	_acted = {}
	_timing = ""


## 被动：〈范围〉〈时机〉多触发一轮（extra_round），返回给 u 带来多一轮的持有者（每个一轮，带 times 的带来 times 轮，
## 列表里重复 times 次）。
## 范围：self 自身；allies 己方全体；first 开战时位于己方第 1 位的角色（持有者自己在第 1 位时没有效果）；
## self_and_second 自身和开战时位于己方第 2 位的角色（持有者自己在第 2 位时只算一次）；
## self_and_front 自身和队列里排在自己前面的 count 位（按当时的队列，count 不写是 1）
func _extra_rounds(u: Unit, timing: String) -> Array:
	var sources := []
	for holder in _holders[u.side].get("extra_round", []):
		var params: Dictionary = holder.special_skills.extra_round
		if params.timing != timing:
			continue
		var counts := false
		match params.scope:
			"self":
				counts = holder == u
			"allies":
				counts = true
			"first":
				counts = u.index == 0 and holder != u
			"self_and_second":
				counts = holder == u or u.index == 1
			"self_and_front":
				var line: Array = fields[u.side]
				var ahead: int = line.find(holder) - line.find(u)
				counts = holder == u or ahead >= 1 and ahead <= params.get("count", 1)
		if counts:
			for k in params.get("times", 1):
				sources.append(holder)
	return sources


## 一组单位按拍结算基础技能；woken 标记被唤醒的那一组，回放据此让它们出列。
## 一个单位的一个技能在一轮里：结算一下（连同"结算时"的被动）→ "触发时"的被动（一轮一次）→
## 多一次：同一拍里接着再结算，每一下分开走伤害流程、数值每次重新读、各带"结算时"的被动 →
## 全部结算完，"触发后"的被动（一轮一次）。拍记下实际结算的单位（actors），没有对象的支援也在里面。
## 不是被唤醒的那一组时，这一拍结算了技能的单位要是这一轮第一次结算东西，就是"触发〈时机〉"：拍之后结算 _on_act
func resolve_beats(units: Array, woken: bool) -> void:
	for skill in CardDB.BASE_SKILLS:
		var effects := []
		var actors := []
		var fired := []
		for u in units:
			if u.base_skills.has(skill):
				actors.append(u.uid)
				fired.append(u)
				effects.append_array(apply_skill(u, skill, u.base_skills[skill]))
				effects.append_array(_on_resolve(u, skill))
				effects.append_array(_on_trigger(u, skill))
				if _holders[u.side].has("extra_resolve"):
					var sources := _extra_resolves(u, skill)
					for k in sources.size():
						var again := apply_skill(u, skill, u.base_skills[skill])
						again.append_array(_on_resolve(u, skill))
						for f in again:
							f.again = k + 1
							f.again_by = sources[k].uid
						effects.append_array(again)
				effects.append_array(_after_trigger(u, skill))
		if not effects.is_empty():
			var beat := {"type": "beat", "skill": skill, "actors": actors, "effects": effects}
			if woken:
				beat.woken = true
			events.append(beat)
		if not woken:
			_on_act(fired)


## 被动：〈范围〉〈技能〉多结算一次（extra_resolve），返回给 u 带来多一次的持有者（每个一次，带 times 的带来 times 次，
## 列表里重复 times 次）。范围：self 自身；allies 己方全体
func _extra_resolves(u: Unit, skill: String) -> Array:
	var sources := []
	for holder in _holders[u.side].extra_resolve:
		var params: Dictionary = holder.special_skills.extra_resolve
		if params.skill == skill and (params.scope == "allies" or holder == u):
			for k in params.get("times", 1):
				sources.append(holder)
	return sources


## 特殊技能的各步：双方带这个时机的特殊技能按 STEPS 的顺序结算，每一步里的每个技能记一个 special 事件。
## 返回被唤醒的单位
func special_steps(actors: Array, timing: String) -> Array:
	var woken := []
	var present := {}
	for u in actors:
		present.merge(u.timed_specials)
	if present.is_empty():
		return woken
	for step in STEPS:
		for skill in STEPS[step]:
			if not present.has(skill):
				continue
			var effects := []
			var fired := []
			for u in actors:
				var params = u.special_skills.get(skill)
				if not (params is Dictionary and timing in params.timings):
					continue
				if step == "record":
					_records["%s/%s" % [u.uid, skill]] = record_special(u, skill)
				else:
					effects.append_array(apply_special(u, skill, params, woken))
					fired.append(u)
			if not effects.is_empty():
				events.append({"type": "special", "skill": skill, "effects": effects})
			_on_act(fired)
	return woken


## "记"：读取并固定要用到的场面，这一轮后面的步骤按这份记录算（双方都有时各按各的记录，互不影响）
func record_special(u: Unit, skill: String) -> Variant:
	var enemies: Array = fields[3 - u.side]
	match skill:
		"copy_skills":
			# 鹦鹉：对方交战位此刻的基础技能（卡面上的数，千机之匣已经翻倍）
			return [enemies[0], enemies[0].base_skills.duplicate()] if not enemies.is_empty() else [null, {}]
		"gain_skill_sum":
			# 炼药师：己方全体基础技能数值之和
			var total := 0
			for partner in fields[u.side]:
				for s in partner.base_skills:
					total += partner.base_skills[s]
			return total
		"execute":
			# 眼镜王蛇：对方交战位此刻的战斗力高于自身时才有（被击杀的按负无穷比）
			return enemies[0] if not enemies.is_empty() and enemies[0].rule_strength() > u.rule_strength() else null
		"damage_half_strength":
			# 沼泽之王：对方交战位此刻战斗力的一半，四舍五入（被击杀的是负无穷，按 0 算）
			return [enemies[0], roundi(enemies[0].rule_strength_nonneg() / 2.0)] if not enemies.is_empty() else [null, 0]
	push_error("BattleSim：%s 没有记录" % skill)
	return null


## 这一轮记下的场面
func _record(u: Unit, skill: String) -> Variant:
	return _records["%s/%s" % [u.uid, skill]]


## 对象（params 是效果的参数）：自身、下 count 位（队列里排在自己后面的）、己方全体、对方全体、对方前 count 位；
## count 不写是 1
func targets(u: Unit, params: Dictionary) -> Array:
	var target: String = params.target
	var count: int = params.get("count", 1)
	match target:
		"self":
			return [u]
		"next":
			return fields[u.side].slice(fields[u.side].find(u) + 1).slice(0, count)
		"allies":
			return fields[u.side].duplicate()
		"enemies":
			return fields[3 - u.side].duplicate()
		"enemy_first":
			return fields[3 - u.side].slice(0, count)
	push_error("BattleSim：未知的对象 %s" % target)
	return []


## 结算一个带时机的特殊技能，返回产生的效果；被唤醒的单位加进 woken
func apply_special(u: Unit, skill: String, params: Dictionary, woken: Array) -> Array:
	match skill:
		"bless":
			# 神佑：下一位获得 N 层庇护（层数叠加）
			var next := next_unit(u)
			return [grant(u, next, "shelter", params.amount)] if next else []
		"grant":
			# 〈对象〉获得〈技能或词条〉：没有的加上，已有的数值相加
			return targets(u, params).map(func(t): return grant(u, t, params.skill, params.amount))
		"copy_skills":
			# 鹦鹉：额外获得一份对方交战位的基础技能（和已有的相加，同"获得"）；带 times 的获得 times 份
			var record: Array = _record(u, skill)
			if record[1].is_empty():
				return []
			for k in params.get("times", 1):
				for s in record[1]:
					grant(u, u, s, record[1][s])
			return [{"kind": "copy", "source": u.uid, "unit": u.uid, "from": record[0].uid, "skills": u.base_skills.duplicate()}]
		"clear_skills":
			# 美杜莎女王：清除对方前两位的基础技能（特殊技能不受影响）
			var effects := []
			for t in targets(u, params):
				if not t.base_skills.is_empty():
					effects.append({"kind": "clear", "source": u.uid, "unit": t.uid, "skills": t.base_skills.keys()})
					t.base_skills = {}
			return effects
		"raise_skills":
			# 风滚草：己方全体的〈技能〉值 +N，只加已经有这个技能的；"any" 是所有基础技能
			var effects := []
			for t in fields[u.side]:
				for s in CardDB.BASE_SKILLS:
					if t.base_skills.has(s) and (params.skill == "any" or params.skill == s):
						effects.append(raise(u, t, s, params.amount))
			return effects
		"gain_skill_sum":
			var amount: int = _record(u, skill)
			return [buff(u, u, amount, skill)] if amount > 0 else []
		"damage_half_strength":
			var record: Array = _record(u, skill)
			return [damage(record[0], record[1], skill, u)] if record[0] else []
		"damage_targets":
			# 大王花：〈对象〉各受到 N 点伤害，走伤害流程。N 是特殊技能的参数，不是基础技能：
			# 改基础技能数值、多结算一次、"伤害 +N"都不管它
			return targets(u, params).map(func(t): return damage(t, params.amount, skill, u))
		"execute":
			# 致命伤害：庇护能挡（消耗一层），没挡下就击杀；对免疫致命的单位是 0 点，不消耗庇护
			var target = _record(u, skill)
			if target == null:
				return []
			if target.special_skills.has("immune_lethal"):
				var hit := damage(target, 0, skill, u)
				hit.immune = true
				return [hit]
			return [kill(target, skill, u)]
		"awaken":
			var next := next_unit(u)
			if next == null:
				return []
			woken.append(next)
			return [{"kind": "awaken", "source": u.uid, "unit": next.uid}]
		"wealth":
			# 财富：获得 N 金币，不改战斗力
			wealth[u.side] += params.amount
			return [{"kind": "wealth", "source": u.uid, "unit": u.uid, "amount": params.amount}]
	push_error("BattleSim：未知的带时机的特殊技能 %s" % skill)
	return []


## 记下一方被动和协战的持有者。被动在持有者还在队列中时生效，同名的各自生效
func _index_holders(side: int) -> void:
	var holders := {}
	for u in fields[side]:
		for id in u.special_skills:
			if id in INDEXED:
				if not holders.has(id):
					holders[id] = []
				holders[id].append(u)
	_holders[side] = holders


## 一方带某个被动、技能对得上的持有者（参数里的 skill 是这个技能，或 "any" 任意基础技能）
func _passive_holders(side: int, passive: String, skill: String) -> Array:
	return _holders[side].get(passive, []).filter(func(holder):
		var wanted: String = holder.special_skills[passive].skill
		return wanted == skill or wanted == CardDB.ANY)


## 被动的效果记下谁的被动（holder）、跟着哪个单位的结算或触发（trigger）
static func _passive(f: Dictionary, holder: Unit, trigger: Unit) -> Dictionary:
	f.holder = holder.uid
	f.trigger = trigger.uid
	return f


## "结算时"的被动，每一下都算（含多一次的每一下）：
## 己方角色结算〈技能〉时，自身战斗力 +N（on_resolve_gain，星辰法师）；
## 对方角色结算〈技能〉时，己方全体战斗力 +N（on_enemy_resolve_gain_all，八咫镜，由对方的持有者结算）
func _on_resolve(u: Unit, skill: String) -> Array:
	var effects := []
	for holder in _passive_holders(u.side, "on_resolve_gain", skill):
		effects.append(_passive(buff(holder, holder, holder.special_skills.on_resolve_gain.amount, "on_resolve_gain"), holder, u))
	for holder in _passive_holders(3 - u.side, "on_enemy_resolve_gain_all", skill):
		for t in fields[holder.side]:
			effects.append(_passive(buff(holder, t, holder.special_skills.on_enemy_resolve_gain_all.amount, "on_enemy_resolve_gain_all"), holder, u))
	return effects


## "触发时"的被动，一个角色的一个技能一轮算一次（多一次不算新的触发）：
## 己方角色触发〈技能〉时，自身战斗力 +N（on_trigger_gain，沼泽触手）；该角色战斗力 +N（on_trigger_boost，队长）；
## 对方交战位受到 N 点伤害（on_trigger_damage，二郎真君：走伤害流程，by 是持有者，对方没有交战位时不打）
func _on_trigger(u: Unit, skill: String) -> Array:
	var effects := []
	for holder in _passive_holders(u.side, "on_trigger_gain", skill):
		effects.append(_passive(buff(holder, holder, holder.special_skills.on_trigger_gain.amount, "on_trigger_gain"), holder, u))
	for holder in _passive_holders(u.side, "on_trigger_boost", skill):
		effects.append(_passive(buff(holder, u, holder.special_skills.on_trigger_boost.amount, "on_trigger_boost"), holder, u))
	var enemies: Array = fields[3 - u.side]
	if not enemies.is_empty():
		for holder in _passive_holders(u.side, "on_trigger_damage", skill):
			effects.append(_passive(damage(enemies[0], holder.special_skills.on_trigger_damage.amount, "on_trigger_damage", holder), holder, u))
	return effects


## "触发后"的被动：己方角色触发〈技能〉后，己方全体的〈技能〉值 +N（on_trigger_raise，萨满）。
## 这个角色这一轮的这个技能全部结算完（含多一次）之后加一次，只加有这个技能的
func _after_trigger(u: Unit, skill: String) -> Array:
	var effects := []
	for holder in _passive_holders(u.side, "on_trigger_raise", skill):
		for t in fields[u.side]:
			if t.base_skills.has(skill):
				effects.append(_passive(raise(holder, t, skill, holder.special_skills.on_trigger_raise.amount), holder, u))
	return effects


## "己方角色触发〈时机〉时，己方全体战斗力 +N"（on_timing_gain_all，神裁者）：units 是刚结算了东西的单位（一步或一拍里的），
## 其中这一轮第一次结算的算一次触发（_acted；多一轮的每一轮各算一次）。持有者在队列中就生效、各加各的，只听己方；
## 加给此刻己方的全体（含持有者、含触发的那一张）。效果单独记一个 special 事件，buff 带 holder 和 trigger
func _on_act(units: Array) -> void:
	var effects := []
	for u in units:
		if _acted.has(u):
			continue
		_acted[u] = true
		for holder in _holders[u.side].get("on_timing_gain_all", []):
			var params: Dictionary = holder.special_skills.on_timing_gain_all
			if params.timing == _timing:
				for t in fields[u.side]:
					effects.append(_passive(buff(holder, t, params.amount, "on_timing_gain_all"), holder, u))
	if not effects.is_empty():
		events.append({"type": "special", "skill": "on_timing_gain_all", "effects": effects})


## 队列里紧挨在后面的己方单位，没有则返回 null
func next_unit(u: Unit) -> Unit:
	var line: Array = fields[u.side]
	var i := line.find(u)
	return line[i + 1] if i + 1 < line.size() else null


## 结算一条基础技能，返回产生的效果
func apply_skill(u: Unit, skill: String, value: int) -> Array:
	var enemies: Array = fields[3 - u.side]
	match skill:
		"rage":
			return [buff(u, u, value, skill)]
		"rally":
			var total := 0
			for partner in fields[u.side]:
				total += partner.base_skills.get("rally", 0)
			return [buff(u, u, total, skill)]
		"support":
			var next := next_unit(u)
			return [buff(u, next, value, skill)] if next else []
		"inspire":
			return fields[u.side].map(func(target): return buff(u, target, value, skill))
		"corrode":
			return [_hit(u, enemies[0], value, skill)] if not enemies.is_empty() else []
		"annihilate":
			return enemies.map(func(target): return _hit(u, target, value, skill))
	push_error("BattleSim：未知的基础技能 %s" % skill)
	return []


## 腐蚀、湮灭的一下。被动：己方角色结算〈技能〉时，伤害 +N（on_resolve_bonus，如蟾蜍），
## 加在这一下上再进伤害流程，卡面数值不变；伤害记下加成来自哪些单位（boosts）
func _hit(u: Unit, target: Unit, value: int, skill: String) -> Dictionary:
	var holders = _holders[u.side].get("on_resolve_bonus")
	if holders == null:
		return damage(target, value, skill, u)
	var bonus := 0
	var boosts := []
	for holder in holders:
		var params: Dictionary = holder.special_skills.on_resolve_bonus
		if params.skill == skill:
			bonus += params.amount
			boosts.append(holder.uid)
	var hit := damage(target, value + bonus, skill, u)
	if not boosts.is_empty():
		hit.boosts = boosts
	return hit


## 获得基础技能或词条：没有的加上，已有的数值相加；没有数值的词条（致命）amount 是 null（battle-rules.md 6.4）。
## 带千机之匣的角色获得的基础技能数值 ×2
func grant(source: Unit, target: Unit, skill: String, amount: Variant) -> Dictionary:
	var base := skill in CardDB.BASE_SKILLS
	if base and target.doubled:
		amount *= 2
	var skills: Dictionary = target.base_skills if base else target.special_skills
	skills[skill] = skills.get(skill, 0) + amount if amount != null else null
	return {"kind": "grant", "source": source.uid, "unit": target.uid, "skill": skill, "amount": amount, "value": skills[skill]}


## 改基础技能的数值，只改已经有的；带千机之匣的角色 ×2
func raise(source: Unit, target: Unit, skill: String, amount: int) -> Dictionary:
	if target.doubled:
		amount *= 2
	target.base_skills[skill] += amount
	return {"kind": "raise", "source": source.uid, "unit": target.uid, "skill": skill, "amount": amount, "value": target.base_skills[skill]}


func buff(source: Unit, target: Unit, amount: int, skill: String) -> Dictionary:
	target.strength += amount
	return {"kind": "buff", "source": source.uid, "unit": target.uid, "skill": skill, "amount": amount, "strength": target.strength}


## 伤害流程：有庇护就挡下这次伤害、消耗一层（先于坚固）→ 否则减去坚固（最低 0）→
## 减半（四舍五入；带"战前时点受到的伤害减半"的在战前时点里，带"受到的非战斗伤害减半"的对撞以外都算，
## 两个都符合也只减一次）→ 扣战力。by 是造成伤害的单位
func damage(target: Unit, amount: int, source: String, by: Unit) -> Dictionary:
	var sheltered := amount > 0 and target.special_skills.has("shelter")
	var sturdy := 0
	var dealt := 0
	var halved := false
	if sheltered:
		_consume_shelter(target)
	else:
		sturdy = target.special_skills.get("sturdy", 0)
		dealt = maxi(0, amount - sturdy)
		var pre_battle: bool = _timing == "pre_battle" and target.special_skills.has("halve_pre_battle_damage")
		var noncombat: bool = source != "clash" and target.special_skills.has("halve_noncombat_damage")
		halved = dealt > 0 and (pre_battle or noncombat)
		if halved:
			dealt = roundi(dealt / 2.0)
	target.strength -= dealt
	var hit := {"kind": "damage", "unit": target.uid, "by": by.uid, "source": source, "amount": amount,
		"sturdy": sturdy, "shelter": sheltered, "dealt": dealt, "strength": target.strength}
	if halved:
		hit.halved = true
	return hit


## 致命（对撞的致命、致命伤害）：有庇护就挡下、消耗一层，别的什么都不发生；没挡下就击杀（killed，效果上也带 killed），
## 不吃坚固和减半、不改记下的战斗力，规则读到的战斗力从此是负无穷，这个时点剩下的步骤里照常行动，判死时一定阵亡
## （battle-rules.md 第 5 节）
func kill(target: Unit, source: String, by: Unit) -> Dictionary:
	var sheltered: bool = target.special_skills.has("shelter")
	var hit := {"kind": "damage", "unit": target.uid, "by": by.uid, "source": source, "amount": 0,
		"sturdy": 0, "shelter": sheltered, "dealt": 0, "strength": target.strength, "lethal": true}
	if sheltered:
		_consume_shelter(target)
	else:
		target.killed = true
		hit.killed = true
	return hit


## 庇护消耗一层，用完就移除
func _consume_shelter(target: Unit) -> void:
	target.special_skills.shelter -= 1
	if target.special_skills.shelter <= 0:
		target.special_skills.erase("shelter")


## 判死：一次性移除双方所有战力 ≤0 和被击杀的单位，返回是否有人阵亡
func settle_death() -> bool:
	var dead := []
	for side in [1, 2]:
		var count := dead.size()
		for u in fields[side]:
			if u.dying():
				dead.append(u.uid)
		if dead.size() > count:
			fields[side] = fields[side].filter(func(u): return not u.dying())
			_index_holders(side)
	if dead.is_empty():
		return false
	events.append({"type": "death", "units": dead})
	return true


## 判胜负和平局，结束时记下 end 事件，返回是否结束。
## 平局：双方同时全灭，或连续 NO_DEATH_ENGAGES 次交战无人阵亡（只在主循环里计数）
func check_winner() -> bool:
	var reason := "wipe"
	if fields[1].is_empty() and fields[2].is_empty():
		winner = 3
	elif fields[2].is_empty():
		winner = 1
	elif fields[1].is_empty():
		winner = 2
	elif _no_death_engages >= NO_DEATH_ENGAGES:
		winner = 3
		reason = "no_death"
	else:
		return false
	events.append({"type": "end", "winner": winner, "reason": reason})
	return true
