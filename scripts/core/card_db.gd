class_name CardDB
## 卡牌数据：读取 data/cards.json 和觉醒牌 data/awakened.json，按 id 查询；装备与角色的合并规则也在这里。
## 字段说明见 data/README.md。

const PATH := "res://data/cards.json"
## 觉醒牌（docs/design/awakening.md）：由 just awaken 按方案从原卡生成，格式同 cards.json。
## 是另一张卡，id 是原卡的 id 加 AWAKENED_SUFFIX，序号、卡图沿用原卡，卡名是原卡名加 AWAKENED_MARK。
## all()、ids() 只有原卡；判断、换算觉醒只用 is_awakened、base_id、awakened_id，别处不要自己拼后缀
const AWAKENED_PATH := "res://data/awakened.json"
## 衍生卡（docs/design/adventure.md 6.3）：天赋、效果牌给的、商店里不卖的牌，格式同 cards.json。
## 不进牌库、图鉴不列（all()、ids() 里没有），has、card 认得；没有卡图时卡面显示图标。is_derived 判断
const DERIVED_PATH := "res://data/derived.json"
const AWAKENED_SUFFIX := "_awakened"
const AWAKENED_MARK := "*"
const TYPES := ["character", "equipment"]
## 下面几个列表的顺序就是显示顺序（docs/design/battle-rules.md 第 1 节），卡面、实时状态、图鉴都按它排
const RACES := ["beast", "human", "elf", "divine", "nature", "treasure"]
const TIMINGS := ["pre_battle", "on_enter", "on_engage"]
## 基础技能，也是结算顺序：作用对象由近及远，先加后减。BattleSim 按它分拍
const BASE_SKILLS := ["rage", "rally", "support", "inspire", "corrode", "annihilate"]
## 特殊技能按所属种族排，同族里词条在前；不属于某个种族的描述型效果在后面，按时点里的步骤排（被动在前），战斗外的（成长）排最后
const SPECIAL_SKILLS := ["backlash", "sturdy", "assist", "immune_lethal", "on_trigger_boost", "awaken", "shelter", "bless",
	"lethal", "on_trigger_gain", "on_resolve_bonus", "halve_pre_battle_damage", "halve_noncombat_damage", "on_trigger_damage",
	"on_trigger_raise", "on_resolve_gain",
	"on_enemy_resolve_gain_all", "on_timing_gain_all", "extra_resolve", "extra_round", "double_skills", "equipment_times",
	"copy_skills", "grant", "clear_skills", "raise_skills", "gain_skill_sum", "damage_half_strength", "damage_targets", "execute",
	"wealth", "grow_each_round"]
## 描述型特殊技能：一种效果一个 id 加参数，不起词条名，卡面写整句（翻译 key 是 effect.<id>，{参数名} 换成参数）。
## grow_each_round（成长装备）是战斗外的效果：每回合开始时 RunState 给场上带着它的角色加战斗力（GROW），BattleSim 认得、不做事
const DESCRIPTIVE_SPECIALS := ["on_trigger_boost", "on_trigger_gain", "on_resolve_bonus", "halve_pre_battle_damage",
	"halve_noncombat_damage", "on_trigger_damage",
	"on_trigger_raise", "on_resolve_gain", "on_enemy_resolve_gain_all", "on_timing_gain_all", "extra_resolve", "extra_round",
	"double_skills", "equipment_times", "copy_skills", "grant", "clear_skills", "raise_skills", "gain_skill_sum",
	"damage_half_strength", "damage_targets", "execute", "grow_each_round"]
## 写成参数字典的特殊技能和它们的参数；不在这里的写数值（如庇护的层数）或 null（如致命、千机之匣）。
## timings：带时机的特殊技能在哪些时机生效（属于特殊技能本身，和卡牌的时机无关）；
## skill：基础技能（"any" 是任意 / 所有基础技能；获得的可以是词条）；amount：数值（获得没有数值的词条时是 null）；
## scope：被动的范围（SCOPES）；timing：作用于哪个时机（多一轮、触发〈时机〉时）；target：对象（TARGETS）
const SPECIAL_PARAMS := {
	"awaken": ["timings"],
	"bless": ["timings", "amount"],
	"on_trigger_gain": ["skill", "amount"],
	"on_trigger_boost": ["skill", "amount"],
	"on_trigger_damage": ["skill", "amount"],
	"on_trigger_raise": ["skill", "amount"],
	"on_resolve_gain": ["skill", "amount"],
	"on_resolve_bonus": ["skill", "amount"],
	"on_enemy_resolve_gain_all": ["skill", "amount"],
	"on_timing_gain_all": ["timing", "amount"],
	"extra_resolve": ["scope", "skill"],
	"extra_round": ["scope", "timing"],
	"equipment_times": ["amount"],
	"copy_skills": ["timings"],
	"grant": ["timings", "target", "skill", "amount"],
	"clear_skills": ["timings", "target"],
	"raise_skills": ["timings", "skill", "amount"],
	"gain_skill_sum": ["timings"],
	"damage_half_strength": ["timings"],
	"damage_targets": ["timings", "target", "amount"],
	"execute": ["timings"],
	"wealth": ["timings", "amount"],
	"grow_each_round": ["amount"],
}
## 战斗外的效果：每回合开始时，带着它的角色（合并之后的特殊技能里有它）战斗力永久 +amount（docs/design/adventure.md 6.3）
const GROW := "grow_each_round"
## 按次数算的效果（多结算一次、多触发一轮、额外获得一份）的参数可以多写一个 times：正整数，不写等于 1（觉醒后是 2）
const COUNTED_SPECIALS := ["extra_resolve", "extra_round", "copy_skills"]
## 被动的范围：自身、己方全体、开战时位于己方第 1 位的角色、自身和开战时位于己方第 2 位的角色、
## 自身和队列里的前 N 位（翻译 key 是 scope.<id>）
const SCOPES := ["self", "allies", "first", "self_and_second", "self_and_front"]
## 对象：自身、下 N 位、己方全体、对方全体、对方前 N 位（翻译 key 是 target.<id>）
const TARGETS := ["self", "next", "allies", "enemies", "enemy_first"]
## 带位数的范围和对象（前 N 位、下 N 位、对方前 N 位）：参数可以多写一个 count，正整数，不写等于 1；
## 卡面上的 {count} 是翻译表的 count.<位数>，最多 MAX_COUNT 位
const COUNTED_RANGES := ["self_and_front", "next", "enemy_first"]
const MAX_COUNT := 4
## "任意 / 所有基础技能"（翻译 key 是 keyword.any）
const ANY := "any"
## 带数值的词条（庇护的层数等），数值是正整数；其余词条（如致命）不带数值，写 null
const VALUED_KEYWORDS := ["backlash", "sturdy", "shelter"]
## 格子：时机、基础技能各两格（通常角色填 1、装备填 2），特殊技能一格。时机格写时机的列表
const TIMING_SLOTS := ["timing_1", "timing_2"]
const SKILL_SLOTS := ["skills_1", "skills_2"]
const SLOTS := ["timing_1", "timing_2", "skills_1", "skills_2", "special_skills"]
const FIELDS := ["id", "no", "type", "star", "races", "strength",
	"timing_1", "timing_2", "skills_1", "skills_2", "special_skills"]
## 装备的格子里写"空"表示清空角色的那一格
const CLEAR := "clear"

static var _cards := {}
static var _awakened := {}
static var _derived := {}


## 全部卡牌（不含觉醒牌）：id -> 卡牌数据，顺序与文件一致
static func all() -> Dictionary:
	if _cards.is_empty():
		_load()
	return _cards


## 全部觉醒牌：id -> 卡牌数据，顺序与原卡一致
static func all_awakened() -> Dictionary:
	all()
	return _awakened


## 认不认得这个 id（原卡、觉醒牌或衍生卡）
static func has(id: String) -> bool:
	return all().has(id) or _awakened.has(id) or _derived.has(id)


## 一张卡，原卡、觉醒牌、衍生卡都认得（不认得的 id 报错，先用 has 查）
static func card(id: String) -> Dictionary:
	var cards := all()
	if cards.has(id):
		return cards[id]
	return _awakened[id] if _awakened.has(id) else _derived[id]


## 衍生卡（不进牌库的那种）
static func is_derived(id: String) -> bool:
	all()
	return _derived.has(id)


## 全部衍生卡：id -> 卡牌数据
static func all_derived() -> Dictionary:
	all()
	return _derived


static func is_awakened(id: String) -> bool:
	all()
	return _awakened.has(id)


## 原卡的 id；本来就是原卡时返回自己
static func base_id(id: String) -> String:
	return id.trim_suffix(AWAKENED_SUFFIX) if is_awakened(id) else id


## 觉醒版的 id（本来就是觉醒牌时返回自己）；没有觉醒版时返回空字符串，装备就是这样
static func awakened_id(id: String) -> String:
	var awakened := base_id(id) + AWAKENED_SUFFIX
	return awakened if is_awakened(awakened) else ""


## 这张卡的原版（awakened 为假）或觉醒版（为真）；没有觉醒版的（装备）是自己。图鉴、选卡区切到觉醒、细看面板的预览用
static func form(id: String, awakened: bool) -> String:
	var other := awakened_id(id) if awakened else base_id(id)
	return other if other != "" else id


## 卡名（当前语言）：觉醒牌是原卡名加 AWAKENED_MARK
static func card_name(id: String) -> String:
	var name := String(TranslationServer.translate("card." + base_id(id)))
	return name + AWAKENED_MARK if is_awakened(id) else name


## 临时加入额外的卡牌（只在本次运行有效），供平衡实验使用，比如白板单位、某张卡的不同数值版本。
## 与已有 id 相同时覆盖原卡（觉醒牌覆盖觉醒牌）
static func add_cards(raw_cards: Array) -> void:
	all()
	for raw in raw_cards:
		var c := _normalize(raw)
		_report(c, "额外的卡牌")
		if _awakened.has(c.id):
			_awakened[c.id] = c
		else:
			_cards[c.id] = c


## 某一类型的全部 id，顺序与文件一致
static func ids(type: String) -> Array:
	return all().keys().filter(func(id): return _cards[id].type == type)


## 角色带上装备（可为空）之后的战斗属性：战斗力、时机、基础技能、特殊技能，以及特殊技能来自哪张卡。
## tags、equip_tags 是角色、装备各自的加成的标签（CardTags，docs/design/adventure.md 6.1），不带时就是 combine_data
static func combine(card_id: String, equip_id: String, tags := [], equip_tags := []) -> Dictionary:
	return CardTags.combine(card(card_id), card(equip_id) if equip_id else {}, tags, equip_tags)


## 装备像一张卡盖在角色卡上（docs/design/battle-rules.md 第 2 节）：
## 逐格处理，装备那一格有内容就覆盖，没有就沿用角色的，写"空"就清空；
## 然后两格合并：时机取并集，基础技能同名相加。战斗力不分格，角色的加上装备的。
## 合并时生效的特殊技能（千机之匣、千机魔女）在这里把数值乘上倍数；printed 为真时不乘，得到卡面上印的数（卡面据此把不同的标紫）
static func combine_data(c: Dictionary, e: Dictionary, printed := false) -> Dictionary:
	var timings := []
	for slot in TIMING_SLOTS:
		timings.append_array(_overlay(c, e, slot, []))
	var special: Dictionary = _overlay(c, e, "special_skills", {})
	var base_skills := {}
	for slot in SKILL_SLOTS:
		var skills: Dictionary = _overlay(c, e, slot, {})
		var k := 1 if printed else skill_times(special, e, slot)
		for skill in skills:
			base_skills[skill] = base_skills.get(skill, 0) + skills[skill] * k
	# 按结算顺序排，数值不大于 0 的去掉
	var sorted := {}
	for skill in BASE_SKILLS:
		if base_skills.get(skill, 0) > 0:
			sorted[skill] = base_skills[skill]
	base_skills = sorted
	var strength: int = c.strength + e.get("strength", 0) * (1 if printed else equipment_times(special))
	if special.has("double_skills") and not printed:
		strength *= 2
	return {
		"strength": strength,
		"timings": TIMINGS.filter(func(t): return t in timings),
		"base_skills": base_skills,
		"special_skills": special.duplicate(),
		# 描述型特殊技能触发时，飘字显示这张卡的名字
		"special_source": e.get("id", "") if e.has("special_skills") else c.get("id", ""),
	}


## 合并后一格基础技能的倍数：千机之匣（自身的基础技能数值翻倍，战斗力也翻倍）两格都 ×2；
## 千机魔女（从装备获得的变为 N 倍）装备填了的那格 ×N。
## special 是合并后的特殊技能：被装备覆盖掉就没有这个效果
static func skill_times(special: Dictionary, e: Dictionary, slot: String) -> int:
	var times := 2 if special.has("double_skills") else 1
	if e.get(slot) is Dictionary:
		times *= equipment_times(special)
	return times


## 装备的战斗力和基础技能的倍数（千机魔女）
static func equipment_times(special: Dictionary) -> int:
	return special.equipment_times.amount if special.has("equipment_times") else 1


## 一格的叠放结果：装备有这格就用装备的（"空"表示清空），否则沿用角色的
static func _overlay(c: Dictionary, e: Dictionary, slot: String, empty: Variant = null) -> Variant:
	var value = e[slot] if e.has(slot) else c.get(slot)
	return empty if value == null or value is String and value == CLEAR else value


## 按显示顺序排列：races 按 RACES，技能字典按 BASE_SKILLS 或 SPECIAL_SKILLS
static func sorted_races(races: Array) -> Array:
	return RACES.filter(func(r): return r in races)


static func sorted_skills(skills: Dictionary) -> Array:
	return (BASE_SKILLS + SPECIAL_SKILLS).filter(func(s): return skills.has(s))


static func _load() -> void:
	for path in [PATH, AWAKENED_PATH, DERIVED_PATH]:
		var into: Dictionary = {PATH: _cards, AWAKENED_PATH: _awakened, DERIVED_PATH: _derived}[path]
		for raw in JSON.parse_string(FileAccess.get_file_as_string(path)):
			var c := _normalize(raw)
			if _cards.has(c.id) or _awakened.has(c.id) or _derived.has(c.id):
				push_error("%s：id 重复 %s" % [path.get_file(), c.id])
			_report(c, path.get_file())
			into[c.id] = c


## JSON 的数字都读成 float，这里把整数转回 int（含特殊技能的参数）；不是整数的留着，校验时报错
static func _normalize(raw: Dictionary) -> Dictionary:
	var c := raw.duplicate(true)
	for field in ["no", "star", "strength"]:
		if c.has(field):
			c[field] = JsonIO.ints(c[field])
	for field in SKILL_SLOTS + ["special_skills"]:
		if c.get(field) is Dictionary:
			# {} 和省略等价：都表示沿用角色的
			if c[field].is_empty():
				c.erase(field)
				continue
			for skill in c[field]:
				var value = c[field][skill]
				if value is Dictionary:
					for key in value:
						value[key] = JsonIO.ints(value[key])
				else:
					c[field][skill] = JsonIO.ints(value)
	return c


## 一张卡有问题就报错（source 是它从哪来：文件名，或"额外的卡牌"）
static func _report(c: Dictionary, source: String) -> void:
	var bad := problems(c)
	if not bad.is_empty():
		push_error("%s：%s 有误：%s" % [source, c.get("id"), ", ".join(bad)])


## 一张卡（_normalize 之后）的问题，没有则为空。每个技能该不该带数值是固定的：
## 基础技能、带数值的词条（VALUED_KEYWORDS）、参数 amount 写正整数；不带数值的词条写 null（写了数值只看有没有）；
## 获得不带数值的词条时 amount 必须写 null
static func problems(c: Dictionary) -> Array:
	var bad := []
	if not (c.get("id") is String and c.id != ""):
		bad.append("缺少 id")
	for field in c:
		if field not in FIELDS:
			bad.append("未知字段 " + field)
	if c.get("type") not in TYPES:
		bad.append("类型 %s" % c.get("type"))
	for field in ["no", "star", "strength"]:
		if c.has(field) and not c[field] is int:
			bad.append("%s 应为整数" % field)
	if c.get("type") == "character" and not c.has("strength"):
		bad.append("角色缺少战斗力")
	if not c.get("races", []) is Array:
		bad.append("races 应为列表")
	else:
		for race in c.get("races", []):
			if race not in RACES:
				bad.append("种族 %s" % race)
	for slot in SLOTS:
		if c.get(slot) is String and c[slot] == CLEAR and c.get("type") != "equipment":
			bad.append("只有装备能写\"空\"：" + slot)
	for slot in TIMING_SLOTS:
		if c.has(slot) and not (c[slot] is String and c[slot] == CLEAR or _valid_timings(c[slot])):
			bad.append("%s 应为时机的列表或 \"clear\"：%s" % [slot, c[slot]])
	for slot in SKILL_SLOTS + ["special_skills"]:
		var value = c.get(slot, {})
		if value is String and value == CLEAR:
			continue
		if not value is Dictionary:
			bad.append("%s 应为技能字典或 \"clear\"" % slot)
			continue
		var known: Array = SPECIAL_SKILLS if slot == "special_skills" else BASE_SKILLS
		for skill in value:
			if skill not in known:
				bad.append("技能 " + skill)
			elif skill in SPECIAL_PARAMS:
				var error := _check_params(value[skill], SPECIAL_PARAMS[skill], skill)
				if error:
					bad.append("%s 的参数%s" % [skill, error])
			elif skill in BASE_SKILLS or skill in VALUED_KEYWORDS:
				if not _positive(value[skill]):
					bad.append("%s 应为正整数" % skill)
			elif not (value[skill] == null or value[skill] is int):
				bad.append("%s 应为 null" % skill)
	return bad


static func _positive(value: Variant) -> bool:
	return value is int and value > 0


## 时机的列表：不空、不重复，都是已知的时机
static func _valid_timings(value) -> bool:
	if not value is Array or value.is_empty():
		return false
	for i in value.size():
		if value[i] not in TIMINGS or value.find(value[i]) != i:
			return false
	return true


## 特殊技能的参数字典：正好是这几个参数，取值合法；没问题返回空字符串。
## amount 写 null 只用于不带数值的词条，获得（grant）不带数值的词条时必须写 null；
## 按次数算的效果（COUNTED_SPECIALS）可以多写一个 times
static func _check_params(params, keys: Array, effect: String) -> String:
	var times: bool = effect in COUNTED_SPECIALS and params is Dictionary and params.has("times")
	var count: bool = params is Dictionary and params.has("count") \
		and (params.get("scope") in COUNTED_RANGES or params.get("target") in COUNTED_RANGES)
	if not params is Dictionary or params.keys().size() != keys.size() + int(times) + int(count) or not keys.all(func(k): return params.has(k)):
		return "应为 %s" % [keys]
	if times and not _positive(params.times):
		return " times 不对：%s" % params.times
	if count and not (_positive(params.count) and params.count <= MAX_COUNT):
		return " count 不对：%s" % params.count
	for key in keys:
		var ok: bool
		match key:
			"timings":
				ok = _valid_timings(params[key])
			"skill":
				ok = params[key] in BASE_SKILLS or params[key] == ANY or params[key] in SPECIAL_SKILLS and params[key] not in SPECIAL_PARAMS
			"amount":
				var skill = params.get("skill")
				var valueless: bool = skill in SPECIAL_SKILLS and skill not in VALUED_KEYWORDS
				if effect == "grant" and valueless:
					ok = params[key] == null
				else:
					ok = _positive(params[key]) or params[key] == null and valueless
			"target":
				ok = params[key] in TARGETS
			"scope":
				ok = params[key] in SCOPES
			"timing":
				ok = params[key] in TIMINGS
		if not ok:
			return " %s 不对：%s" % [key, params[key]]
	return ""
