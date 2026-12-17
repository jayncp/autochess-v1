class_name LevelDB
## 关卡数据：读取 data/levels.json（字段见 data/README.md，规则见 docs/design/levels.md）。
## enemy 是敌方阵容 [[角色, 装备], ...]（装备为空字符串表示不带），hand 是玩家手牌（按发牌顺序），
## group 是哪一组（tutorial 教学关、puzzle 解谜关），slots（可选）是我方能用的卡位数，默认 7；
## diamonds（可选）是第一次通关给几个钻石，terms（可选）是开场的框里列说明的时机和词条。
## 教学关按顺序解锁（过了上一关才能打下一关，开发模式下都能打），进关时弹开场的文字（翻译表 level_intro.<id>）。

const PATH := "res://data/levels.json"
## 关卡的组，按关卡选择里标签页的顺序
const GROUPS := ["tutorial", "puzzle"]

static var _levels := {}


## 全部关卡：id -> 关卡数据，顺序与文件一致
static func all() -> Dictionary:
	if _levels.is_empty():
		for level in JSON.parse_string(FileAccess.get_file_as_string(PATH)):
			_check(level)
			_levels[level.id] = level
	return _levels


static func level(id: String) -> Dictionary:
	return all()[id]


## 一组的关卡，按文件的先后
static func in_group(group: String) -> Array:
	return all().keys().filter(func(id): return _levels[id].group == group)


## 在自己那一组里是第几关（从 1 起）
static func number(id: String) -> int:
	return in_group(level(id).group).find(id) + 1


## 同一组里的下一关；这一组的最后一关是 ""
static func next(id: String) -> String:
	var ids := in_group(level(id).group)
	var index := ids.find(id)
	return ids[index + 1] if index + 1 < ids.size() else ""


## 能不能打：教学关要过了上一关（第一关、通关过的总能打）；开发模式下都能打
static func is_unlocked(id: String) -> bool:
	var group: String = level(id).group
	var index := in_group(group).find(id)
	return GameSettings.dev_mode or group != "tutorial" or index == 0 or SaveData.is_cleared(id) or SaveData.is_cleared(in_group(group)[index - 1])


## 这一组都通关了（没有关卡的组不算）
static func group_cleared(group: String) -> bool:
	var ids := in_group(group)
	return not ids.is_empty() and ids.all(func(id): return SaveData.is_cleared(id))


## 有没有开场的文字：教学关有
static func has_intro(id: String) -> bool:
	return level(id).group == "tutorial"


## 开场的框里列说明的时机和词条，格式同细看面板的说明（CardDetail.terms）：[类型, id, 数值]，数值写成 N（说明里没有 N 的是 null）
static func terms(id: String) -> Array:
	var result := []
	for term in level(id).get("terms", []):
		if term in CardDB.TIMINGS:
			result.append(["timing", term, null])
		elif term in CardDB.BASE_SKILLS:
			result.append(["base", term, "N"])
		else:
			result.append(["special", term, "N" if "N" in TranslationServer.translate("keyword_desc." + term) else null])
	return result


## 打赢了这一关：记通关；第一次通关（以前从没通关过，清除闯关记录之后再通关不算）给这一关的钻石；再按条件发一遍皮肤。
## 返回 {diamonds: 这次给的钻石, skins: 这次新拿到的皮肤}
static func clear(id: String) -> Dictionary:
	var diamonds: int = level(id).get("diamonds", 0)
	var first := SaveData.mark_cleared(id, diamonds)
	return {"diamonds": diamonds if first else 0, "skins": SkinDB.grant()}


static func _check(level: Dictionary) -> void:
	var cards := CardDB.all()
	var refs: Array = level.hand.duplicate()
	for unit in level.enemy:
		refs.append(unit[0])
		if unit[1] != "":
			refs.append(unit[1])
	for id in refs:
		if not cards.has(id):
			push_error("levels.json：%s 引用了不存在的卡 %s" % [level.id, id])
	if not level.get("group") in GROUPS:
		push_error("levels.json：%s 的 group 要是 %s 之一" % [level.id, ", ".join(GROUPS)])
	if level.has("slots"):
		level.slots = int(level.slots)
		if level.slots < 1 or level.slots > 7:
			push_error("levels.json：%s 的卡位数 %d 应在 1 到 7 之间" % [level.id, level.slots])
	if level.has("diamonds"):
		level.diamonds = int(level.diamonds)
		if level.diamonds < 0:
			push_error("levels.json：%s 的钻石 %d 不能是负数" % [level.id, level.diamonds])
	for term in level.get("terms", []):
		if not (term in CardDB.TIMINGS or term in CardDB.BASE_SKILLS or term in CardDB.SPECIAL_SKILLS and term not in CardDB.DESCRIPTIVE_SPECIALS):
			push_error("levels.json：%s 的 terms 里 %s 不是时机或词条" % [level.id, term])
