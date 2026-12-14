class_name SkinDB
## 卡牌的皮肤（规则见 docs/design/adventure.md 第 11.2 节）：只换卡图，不改数值、卡名、阵容码。一张卡（原卡）可以有几张皮肤，加上原版；
## 玩家给每张卡选一张用着的（默认原版），所有地方都按用着的取图（CardArt.art）。
## 读取 data/skins.json（字段见 data/README.md），加载时校验，出错报错。id 是"卡的 id.系列的 id"，图在 assets/skins/<卡>/<系列>.png；
## 系列的名字在翻译表 skin.<系列>，品质 skin_quality.<品质>。
## 解锁（一张一种）：buy 用钻石买（价格）；clear 冒险这一档难度第一次通关（看进度存档里这一档的通关次数）；
## levels 这一组关卡全部通关（tutorial 是教学关，还没做，现在拿不到）。达成条件的由 grant 记进进度存档：启动时补一遍，一局结束时再问一遍。
## 有的、用着的存在进度存档（SaveData）里。

const PATH := "res://data/skins.json"
## 品质，从低到高：普通、精良、史诗、传说、典藏
const QUALITIES := ["common", "rare", "epic", "legendary", "collector"]
## 解锁的方式
const UNLOCKS := ["buy", "clear", "levels"]
## levels 能写的关卡的组：教学关
const LEVEL_GROUPS := ["tutorial"]

static var _skins := {}


## 全部皮肤：id -> 数据，顺序与文件一致
static func all() -> Dictionary:
	if _skins.is_empty():
		_load()
	return _skins


static func has(id: String) -> bool:
	return all().has(id)


## 一张皮肤（不认得的 id 报错，先用 has 查）
static func skin(id: String) -> Dictionary:
	return all()[id]


## 这张卡（原卡的 id）的皮肤，按文件的先后；没有是 []
static func of_card(card: String) -> Array:
	return all().keys().filter(func(id): return _skins[id].card == card)


static func art_path(id: String) -> String:
	return "res://assets/skins/%s/%s.png" % [skin(id).card, skin(id).series]


## 皮肤的名字（系列的名字，"国风墨韵"）
static func series_name(id: String) -> String:
	return String(TranslationServer.translate("skin." + skin(id).series))


## 对外的名字："卡名-皮肤名"（"齐天大圣-国风墨韵"）
static func full_name(id: String) -> String:
	return "%s-%s" % [CardDB.card_name(skin(id).card), series_name(id)]


static func quality_name(quality: String) -> String:
	return String(TranslationServer.translate("skin_quality." + quality))


# ---- 玩家的 ----

static func owns(id: String) -> bool:
	return id in SaveData.skins_owned()


## 这张卡（原卡的 id）用着的皮肤：存档里记的、认得、是这张卡的、有了的；不然是原版 ""
static func using(card: String) -> String:
	var id := SaveData.skin_using(card)
	return id if has(id) and skin(id).card == card and owns(id) else ""


## 能不能给这张卡换上 id（"" 是原版）：原版、这张卡的、有了的
static func can_use(card: String, id: String) -> bool:
	return id == "" or has(id) and skin(id).card == card and owns(id)


## 给这张卡换上 id（"" 是原版）；不能换时什么都不做
static func use(card: String, id: String) -> void:
	if can_use(card, id):
		SaveData.set_skin_using(card, id)


## 用钻石买的价格；不能买的是 0
static func price(id: String) -> int:
	return int(skin(id).unlock.get("buy", 0))


## 能不能买：""（能）、owned（已经有了）、not_for_sale（要达成条件）、poor（钻石不够）
static func can_buy(id: String) -> String:
	if owns(id):
		return "owned"
	if price(id) <= 0:
		return "not_for_sale"
	if SaveData.diamonds() < price(id):
		return "poor"
	return ""


## 买：扣钻石、记下这张皮肤；不能买时什么都不做，返回 false。不自动换上
static func buy(id: String) -> bool:
	return can_buy(id) == "" and SaveData.buy_skin(id, price(id))


## 条件（clear、levels）达成了没有；买的总是 false
static func earned(id: String) -> bool:
	var unlock: Dictionary = skin(id).unlock
	if unlock.has("clear"):
		return SaveData.adventure_stats(unlock.clear).cleared > 0
	if unlock.has("levels"):
		return false  # 教学关还没做（docs/plans/diamonds-skins.md 第 4 节），做了再接上
	return false


## 按条件发：达成了条件、还没有的记进进度存档，返回这次新拿到的（按文件的先后）。启动时（读完存档）、一局结束时调
static func grant() -> Array:
	var found := all().keys().filter(func(id): return not owns(id) and earned(id))
	SaveData.add_skins(found)
	return found


# ---- 读取和检查 ----

static func _load() -> void:
	for raw in JSON.parse_string(FileAccess.get_file_as_string(PATH)):
		var row: Dictionary = JsonIO.ints(raw)
		var bad := problems(row)
		if _skins.has(row.get("id")):
			bad.append("id 重复")
		if bad:
			push_error("skins.json：%s 有误：%s" % [row.get("id"), ", ".join(bad)])
		_skins[row.id] = row


## 一张皮肤的问题，没有则为空：卡是原卡、id 是"卡.系列"、品质、解锁的写法、图在不在
static func problems(row: Dictionary) -> Array:
	var bad := []
	var card = row.get("card")
	var series = row.get("series")
	if not card is String or not CardDB.has(card) or CardDB.base_id(card) != card or CardDB.is_derived(card):
		bad.append("card 要是原卡的 id：%s" % card)
	if not series is String or series == "" or "." in series:
		bad.append("series 要是不带点的 id：%s" % series)
	elif row.get("id") != "%s.%s" % [card, series]:
		bad.append("id 要是“卡.系列”：%s" % row.get("id"))
	if not row.get("quality") in QUALITIES:
		bad.append("quality 要是 %s 之一" % ", ".join(QUALITIES))
	var unlock = row.get("unlock")
	if not unlock is Dictionary or unlock.size() != 1 or not unlock.keys()[0] in UNLOCKS:
		bad.append("unlock 要是 %s 里的一项" % ", ".join(UNLOCKS))
	elif unlock.has("buy") and (not unlock.buy is int or unlock.buy <= 0):
		bad.append("buy 要是正整数")
	elif unlock.has("clear") and not (unlock.clear is String and RunConfig.has_difficulty(unlock.clear)):
		bad.append("clear 要是难度的 id")
	elif unlock.has("levels") and not unlock.levels in LEVEL_GROUPS:
		bad.append("levels 要是 %s 之一" % ", ".join(LEVEL_GROUPS))
	if not bad and not ResourceLoader.exists("res://assets/skins/%s/%s.png" % [card, series]):
		bad.append("没有图 assets/skins/%s/%s.png" % [card, series])
	return bad
