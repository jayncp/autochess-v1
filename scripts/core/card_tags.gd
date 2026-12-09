class_name CardTags
## 加成的标签（docs/plans/card-tags.md 第 3 节）：跟着牌走的加成。一条是 {kind, 参数…, source, count}：
## kind 是哪一种（KINDS），source 是来源（天赋、效果牌的 id），count 是同一来源同样的加成加了几次（可以不写，等于 1；数值乘它）。
## 标签里存的是当时的数：以后调了数值，已经打上去的不变。
##
## 每种在 KINDS 里登记一项，加一种新的加成只动这一处：
## - params：参数（必须写的；optional 里的可以不写），check(tag)：参数的问题（没有是 []）；
## - stage：什么时候作用。card 是加在这张牌自己的卡上（角色、装备各自的），再照原来的规则合并（CardDB.combine_data），
##   千机之匣、千机魔女照样乘；merged 是合并之后再加，装备盖不掉；
## - apply(卡, tag, n)：作用一次（n 是数值的倍数，即 count），改的是传进来的那份；
## - round(tag)：每回合开始时这条自己长一次（可以不写；成长）：改 tag 本身，返回长了没有；
## - active：在细看面板里一直算生效（成长从 0 开始时也是）；
## - text(tag, n)：细看面板里写的一句（"战斗力 +5""狂暴 +2""附加：庇护1"）。加到卡本身的直接写数；合并之后最后给的（merged）
##   一律写"附加"（词条 keyword.attach，说明 keyword_desc.attach：加在角色和装备之外，不会被装备换掉或清空）。
## 牌本身的数（CardDB）永远不改：卡面、战斗用的都是 combine 每次现算的。

## 写法：stage、参数，各自的校验、作用和文字（放的是函数，只能写成 static var，当常量用，不要改）
static var KINDS := {
	"strength": {"stage": "card", "params": ["amount"], "check": _check_amount, "apply": _apply_strength, "text": _text_strength},
	"skills": {"stage": "card", "params": ["amount"], "optional": ["skill"], "check": _check_skills, "apply": _apply_skills,
		"text": _text_skills},
	"timing": {"stage": "merged", "params": ["timing"], "check": _check_timing, "apply": _apply_timing, "text": _text_timing},
	"keyword": {"stage": "merged", "params": ["keyword", "amount"], "check": _check_keyword, "apply": _apply_keyword,
		"text": _text_keyword},
	"awaken": {"stage": "merged", "params": ["timing"], "check": _check_timing, "apply": _apply_awaken, "text": _text_awaken},
	"grow": {"stage": "card", "params": ["amount", "total"], "check": _check_grow, "apply": _apply_grow, "text": _text_grow,
		"round": _round_grow, "active": true},
}
## 每条都有的字段
const COMMON := ["kind", "source", "count"]
## "附加"这个词条的 id（翻译 keyword.attach、keyword_desc.attach）：合并之后最后给的时机、词条、唤醒都写"附加"
const ATTACH := "attach"
## 词条的标签能给的：没有参数的特殊技能里不是描述型效果的（庇护、坚固、反噬带层数，致命、协战、免疫致命不带）
static var KEYWORDS: Array = CardDB.SPECIAL_SKILLS.filter(func(s): return not s in CardDB.SPECIAL_PARAMS and not s in CardDB.DESCRIPTIVE_SPECIALS)


## 角色（c）带上装备（e，可为空）、各带各的标签之后的战斗属性（同 CardDB.combine_data 的结果）：
## 先把 card 那种标签加到各自的卡上，照原来的规则合并，再加 merged 那种。不带标签时和 combine_data 逐项相同
static func combine(c: Dictionary, e: Dictionary, tags: Array, equip_tags: Array, printed := false) -> Dictionary:
	var merged := CardDB.combine_data(on_card(c, tags), on_card(e, equip_tags) if e else {}, printed)
	return after_merge(merged, tags + equip_tags)


## 一张卡加上 card 那种标签之后（一份新的；没有这种标签时原样返回）
static func on_card(card: Dictionary, tags: Array) -> Dictionary:
	var out := card
	for tag in tags:
		if KINDS[tag.kind].stage == "card":
			if is_same(out, card):
				out = card.duplicate(true)
			KINDS[tag.kind].apply.call(out, tag, tag.get("count", 1))
	return out


## 合并之后的战斗属性加上 merged 那种标签（一份新的；没有这种标签时原样返回）
static func after_merge(merged: Dictionary, tags: Array) -> Dictionary:
	var out := merged
	for tag in tags:
		if KINDS[tag.kind].stage == "merged":
			if is_same(out, merged):
				out = merged.duplicate(true)
			KINDS[tag.kind].apply.call(out, tag, tag.get("count", 1))
	return out


## 加一条标签：已经有同一来源、同样的一条（只差 count）就把次数加上去，否则接在后面。改的是 tags 本身
static func add(tags: Array, tag: Dictionary) -> void:
	var bare := _without_count(tag)
	for old in tags:
		if _without_count(old) == bare:
			old["count"] = old.get("count", 1) + tag.get("count", 1)
			return
	tags.append(tag.duplicate(true))


## 每回合开始时让 tags 里会长的（成长）各长一次：返回长了的那几条
static func on_round(tags: Array) -> Array:
	var grown := []
	for tag in tags:
		if KINDS.has(tag.get("kind")) and KINDS[tag.kind].has("round") and KINDS[tag.kind].round.call(tag):
			grown.append(tag)
	return grown


## 细看面板里写的一句（数值已经乘了 count）
static func text(tag: Dictionary) -> String:
	return KINDS[tag.kind].text.call(tag, tag.get("count", 1))


## 细看面板的"加成"：让这张牌的数变了的原因，一个来源一行 {group, name, times, parts}，按第一次出现的先后：
## - group：card 是角色的标签（牌自己的和全队的加成），equip 是装备的标签，times 是千机之匣、千机魔女这类合并时乘的倍数（最后算）；
## - times：同一种加成加了几次（一行只有一种、加了不止一次时，否则是 0）；
## - parts：这一行的几种加成 {text, active, attach}。同一来源同样的合成一种、次数相加；active 为假是没生效（去掉它数不变，
##   比如装备把角色的基础技能那一格换掉了），attach 是附加的（合并之后最后给的）。
## c 是角色（单独的装备给 {}）；倍数只在数真的被乘过时列
static func explain(c: Dictionary, e: Dictionary, tags: Array, equip_tags: Array) -> Array:
	var character := c if c else {"strength": 0}
	var all := combine(character, e, tags, equip_tags)
	var out := []
	for group in [["card", tags], ["equip", equip_tags]]:
		var own: Array = group[1]
		for line in _by_source(own):
			var parts := []
			for tag in line.tags:
				var rest := own.filter(func(t): return not (t.source == tag.source and _without_count(t) == _without_count(tag)))
				var without := combine(character, e, rest if group[0] == "card" else tags, rest if group[0] == "equip" else equip_tags)
				parts.append({"text": text(tag), "active": without != all or KINDS[tag.kind].get("active", false), "attach": KINDS[tag.kind].stage == "merged"})
			var times: int = line.tags[0].get("count", 1) if line.tags.size() == 1 else 0
			out.append({"group": group[0], "name": source_name(line.source), "times": times if times > 1 else 0, "parts": parts})
	if c and combine(character, e, tags, equip_tags, true) != all:
		var specials: Dictionary = all.special_skills
		var holder := CardDB.card_name(all.special_source)
		if specials.has("double_skills"):
			out.append({"group": "times", "name": holder, "times": 0, "parts": [{"text": _t("tag.double_skills"), "active": true, "attach": false}]})
		if specials.has("equipment_times"):
			var times_text := _t("tag.equipment_times") % specials.equipment_times.amount
			out.append({"group": "times", "name": holder, "times": 0, "parts": [{"text": times_text, "active": true, "attach": false}]})
	return out


## 按来源分组（按第一次出现的先后）：[{source, tags: 同一来源同样的合成一条（CardTags.add）}]
static func _by_source(tags: Array) -> Array:
	var groups := {}
	for tag in tags:
		if not groups.has(tag.source):
			groups[tag.source] = []
		add(groups[tag.source], tag)
	return groups.keys().map(func(source): return {"source": source, "tags": groups[source]})


## 来源的名字：天赋有名字写名字，还没有名字时写"天赋·类别"；效果牌写它的名字；认不得的写 id
static func source_name(source: String) -> String:
	if TalentDB.has(source):
		var name := _t("talent." + source)
		return name if name != "talent." + source else _t("tag.talent") % _t("talent_category." + TalentDB.talent(source).category)
	return ItemDB.item_name(source) if ItemDB.has(source) else source


## 认不认得这一条（存档、对局记录里来自以后版本的标签不认得）。经过 JSON 的整数（读回来是小数）也认
static func known(tag: Variant) -> bool:
	if not tag is Dictionary:
		return false
	var whole := {}
	for key in tag:
		var value = tag[key]
		whole[key] = int(value) if value is float and value == floorf(value) else value
	return problems(whole).is_empty()


## 一条标签的问题，没有则为空：认得的种类，正好是这些字段，来源是文字，次数是正整数，各自的参数
static func problems(tag: Dictionary) -> Array:
	var kind = tag.get("kind")
	if not KINDS.has(kind):
		return ["kind %s" % kind]
	var def: Dictionary = KINDS[kind]
	var bad := []
	for key in tag:
		if not key in COMMON + def.params + def.get("optional", []):
			bad.append("多了 %s" % key)
	for key in def.params:
		if not tag.has(key):
			bad.append("%s 要写 %s" % [kind, key])
	if not tag.get("source") is String or tag.source == "":
		bad.append("source 要写来源")
	if tag.has("count") and not (tag.count is int and tag.count > 0):
		bad.append("count 要是正整数")
	if bad:
		return bad
	return def.check.call(tag)


static func _without_count(tag: Dictionary) -> Dictionary:
	var out := tag.duplicate(true)
	out.erase("count")
	return out


## "+5"、"−3"
static func _signed(n: int) -> String:
	return "+%d" % n if n >= 0 else "−%d" % -n


static func _t(key: String) -> String:
	return String(TranslationServer.translate(key))


# ---- 战斗力：加到战斗力上（装备的战斗力加到装备上，千机魔女照样乘）----

static func _check_amount(tag: Dictionary) -> Array:
	return [] if tag.amount is int and tag.amount != 0 else ["amount 要是不为 0 的整数"]


static func _apply_strength(card: Dictionary, tag: Dictionary, n: int) -> void:
	card["strength"] = card.get("strength", 0) + tag.amount * n


static func _text_strength(tag: Dictionary, n: int) -> String:
	return _t("tag.strength") % _signed(tag.amount * n)


# ---- 成长（docs/plans/target-items.md 第 5 节）：每回合开始时 total（已经长了的战斗力）+ amount，加到这张卡的战斗力上 ----

static func _check_grow(tag: Dictionary) -> Array:
	return [] if tag.amount is int and tag.amount > 0 and tag.total is int and tag.total >= 0 else ["成长的 amount 要是正整数、total 不小于 0"]


static func _apply_grow(card: Dictionary, tag: Dictionary, _n: int) -> void:
	card["strength"] = card.get("strength", 0) + tag.total


static func _round_grow(tag: Dictionary) -> bool:
	tag["total"] = tag.total + tag.amount
	return true


static func _text_grow(tag: Dictionary, _n: int) -> String:
	return _t("tag.grow") % [tag.amount, tag.total]


# ---- 基础技能：这张卡有的基础技能各加这么多；写了 skill 的只加那一种，卡上没有就不加 ----

static func _check_skills(tag: Dictionary) -> Array:
	var bad := _check_amount(tag)
	if tag.has("skill") and not tag.skill in CardDB.BASE_SKILLS:
		bad.append("skill 要是基础技能")
	return bad


## 同一种技能在两格里都有时只加第一格（现在的卡都只在一格里）
static func _apply_skills(card: Dictionary, tag: Dictionary, n: int) -> void:
	var done := []
	for slot in CardDB.SKILL_SLOTS:
		var skills = card.get(slot)
		if not skills is Dictionary:
			continue
		for skill in skills:
			if skill in done or tag.has("skill") and skill != tag.skill:
				continue
			skills[skill] += tag.amount * n
			done.append(skill)


static func _text_skills(tag: Dictionary, n: int) -> String:
	return _t("tag.skills") % [_t("keyword." + tag.get("skill", CardDB.ANY)), _signed(tag.amount * n)]


# ---- 时机：合并之后附加这个时机（装备换了时机也还在）----

static func _check_timing(tag: Dictionary) -> Array:
	return [] if tag.timing in CardDB.TIMINGS else ["timing 要是时机"]


static func _apply_timing(merged: Dictionary, tag: Dictionary, _n: int) -> void:
	if not tag.timing in merged.timings:
		merged["timings"] = CardDB.TIMINGS.filter(func(t): return t in merged.timings or t == tag.timing)


static func _text_timing(tag: Dictionary, _n: int) -> String:
	return _t("tag.timing") % _t("timing." + tag.timing)


# ---- 词条：合并之后附加（庇护这类带层数的加层数，致命这类没有数值的 amount 写 null）----

static func _check_keyword(tag: Dictionary) -> Array:
	if not tag.keyword in KEYWORDS:
		return ["keyword 要是词条：%s" % ", ".join(KEYWORDS)]
	var valued: bool = tag.keyword in CardDB.VALUED_KEYWORDS
	if valued and not (tag.amount is int and tag.amount > 0) or not valued and tag.amount != null:
		return ["%s 的 amount 要写%s" % [tag.keyword, "正整数" if valued else " null"]]
	return []


static func _apply_keyword(merged: Dictionary, tag: Dictionary, n: int) -> void:
	var specials: Dictionary = merged.special_skills
	if tag.keyword in CardDB.VALUED_KEYWORDS:
		specials[tag.keyword] = specials.get(tag.keyword, 0) + tag.amount * n
	else:
		specials[tag.keyword] = null


## "附加：庇护1""附加：致命"（同卡面上的写法）
static func _text_keyword(tag: Dictionary, n: int) -> String:
	var name := _t("keyword." + tag.keyword)
	return _t("tag.attach") % (name + str(tag.amount * n) if tag.amount != null else name)


# ---- 唤醒：合并之后附加"这个时机：唤醒"（已经有唤醒的，时机并在一起）----

static func _apply_awaken(merged: Dictionary, tag: Dictionary, _n: int) -> void:
	var specials: Dictionary = merged.special_skills
	var timings: Array = specials.awaken.timings if specials.get("awaken") is Dictionary else []
	specials["awaken"] = {"timings": CardDB.TIMINGS.filter(func(t): return t in timings or t == tag.timing)}


## "附加：战前唤醒下一位"
static func _text_awaken(tag: Dictionary, _n: int) -> String:
	return _t("tag.attach_awaken") % _t("timing." + tag.timing)
