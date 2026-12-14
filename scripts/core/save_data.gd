class_name SaveData
## 进度存档：user://save.json，格式和升级规则见 docs/design/save-data.md。闯关的通关记录、冒险每一档难度的战绩、钻石、皮肤。
## 静态类，启动时 load() 一次，改了立刻保存。
## - 写入（JsonIO.write）：先写 .tmp，原文件改名为 .bak，再把 .tmp 改名为正式文件；写到一半出错，原来的存档还在。
## - 读取：正式文件读不了时用 .bak 恢复，备份也不行就从空进度开始；读不了的正式文件改名为 .broken 留着。
## - 版本：读到比游戏新的版本（旧游戏打开新存档）时只读不写，免得覆盖新内容。
## 读取时遇到的问题记在 notice（翻译 key），由主菜单弹一次通知。

const VERSION := 1

## 文件路径；测试里改成测试专用的文件
static var path := "user://save.json"
## 读取时遇到的问题（翻译 key），没有为空；主菜单通知后清空
static var notice := ""
## 存档来自更新版本的游戏：只读不写
static var read_only := false
static var _data := _empty()


static func load() -> void:
	notice = ""
	read_only = false
	_data = _empty()
	var backup := path + ".bak"
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(backup):
		return  # 还没有存档
	var data = _read(path)
	if data == null:
		if FileAccess.file_exists(path):
			DirAccess.rename_absolute(path, path + ".broken")
		data = _read(backup)
		notice = "ui.save.reset" if data == null else "ui.save.restored"
		if data == null:
			return
	if data.version > VERSION:
		read_only = true
		notice = "ui.save.newer"
	# 以后改格式时，在这里按版本号逐级升级旧存档（现在只有版本 1）；后来加的字段，旧存档没有时用默认值
	# 拿掉了的关卡（认不得的 id）的记录丢掉，下次保存时就没有了
	for id in data.levels.keys():
		if not LevelDB.all().has(id) or not data.levels[id] is Dictionary:
			data.levels.erase(id)
	if not data.get("adventure") is Dictionary:
		data["adventure"] = {}
	data["diamonds"] = int(data.diamonds) if data.get("diamonds") is float else 0
	var skins = data.get("skins")
	if not skins is Dictionary:
		skins = {}
	data["skins"] = {"owned": skins.owned if skins.get("owned") is Array else [], "using": skins.using if skins.get("using") is Dictionary else {}}
	_data = data


static func save() -> void:
	if read_only:
		return
	JsonIO.write(path, JSON.stringify(_data, "\t").to_utf8_buffer(), true)


static func is_cleared(level_id: String) -> bool:
	var entry = _data.levels.get(level_id)
	return entry is Dictionary and entry.get("cleared") == true


## 记下通关，返回是不是第一次通关（以前从没通关过：没有第一次通关的时间）。第一次通关时记时间、加 diamonds 个钻石，
## 和通关一起存一次；已通关的不变；清除闯关记录之后再通关只记通关
static func mark_cleared(level_id: String, diamonds := 0) -> bool:
	if is_cleared(level_id):
		return false
	var entry: Dictionary = _data.levels.get(level_id, {})
	var first := not entry.has("first_cleared")
	entry["cleared"] = true
	if first:
		entry["first_cleared"] = Time.get_datetime_string_from_system()
		_data.diamonds += maxi(0, diamonds)
	_data.levels[level_id] = entry
	save()
	return first


## 清除闯关记录：通关都去掉（教学关又要从第一关打起），第一次通关的时间留着（再通关不再给钻石）
static func clear_levels() -> void:
	for entry in _data.levels.values():
		entry.erase("cleared")
	save()


## 冒险一档难度的战绩：{played: 开了几局, cleared: 通关几次, best: 最远到第几回合}；没打过是全 0
static func adventure_stats(difficulty: String) -> Dictionary:
	var entry: Dictionary = _data.adventure.get(difficulty, {})
	return {"played": int(entry.get("played", 0)), "cleared": int(entry.get("cleared", 0)), "best": int(entry.get("best", 0))}


## 开了一局（turn 是开始的回合，从对局记录接着打的不是 1）：局数加一，最远的回合跟着更新
static func note_run_start(difficulty: String, turn: int) -> void:
	var stats := adventure_stats(difficulty)
	stats["played"] += 1
	stats["best"] = maxi(stats.best, turn)
	_data.adventure[difficulty] = stats
	save()


## 进入了第 turn 回合：比最远的远才写
static func note_turn(difficulty: String, turn: int) -> void:
	var stats := adventure_stats(difficulty)
	if turn <= stats.best:
		return
	stats["best"] = turn
	_data.adventure[difficulty] = stats
	save()


## 通关了一局
static func note_clear(difficulty: String) -> void:
	var stats := adventure_stats(difficulty)
	stats["cleared"] += 1
	_data.adventure[difficulty] = stats
	save()


## 有几个钻石
static func diamonds() -> int:
	return _data.diamonds


## 加钻石（冒险的一局结束时；教学关第一次通关的在 mark_cleared 里一起加）
static func add_diamonds(amount: int) -> void:
	if amount <= 0:
		return
	_data.diamonds += amount
	save()


## 把钻石改成这个数（调试）
static func set_diamonds(amount: int) -> void:
	_data.diamonds = maxi(0, amount)
	save()


## 有的皮肤（皮肤的 id，按拿到的先后）。规则在 SkinDB
static func skins_owned() -> Array:
	return _data.skins.owned


## 拿到几张皮肤（已经有的跳过），存一次
static func add_skins(ids: Array) -> void:
	var added := false
	for id in ids:
		if not id in _data.skins.owned:
			_data.skins.owned.append(id)
			added = true
	if added:
		save()


## 收回一张皮肤（调试）：用着的也换回原版
static func remove_skin(id: String) -> void:
	_data.skins.owned.erase(id)
	for card in _data.skins.using.keys():
		if _data.skins.using[card] == id:
			_data.skins.using.erase(card)
	save()


## 买一张皮肤：钻石够就扣掉、记下这张皮肤，一起存一次，返回 true；不够什么都不改
static func buy_skin(id: String, price: int) -> bool:
	if _data.diamonds < price:
		return false
	_data.diamonds -= price
	if not id in _data.skins.owned:
		_data.skins.owned.append(id)
	save()
	return true


## 这张卡（原卡的 id）用着的皮肤；原版是 ""
static func skin_using(card: String) -> String:
	var skin = _data.skins.using.get(card, "")
	return skin if skin is String else ""


## 给这张卡换上一张皮肤；"" 是换回原版
static func set_skin_using(card: String, skin: String) -> void:
	if skin == "":
		_data.skins.using.erase(card)
	else:
		_data.skins.using[card] = skin
	save()


static func _empty() -> Dictionary:
	return {"version": VERSION, "levels": {}, "adventure": {}, "diamonds": 0, "skins": {"owned": [], "using": {}}}


## 读一个存档文件：不存在、不是合法的 JSON、缺版本号或关卡记录时返回 null
static func _read(file_path: String) -> Variant:
	var data = JsonIO.read_versioned(file_path)
	return data if data != null and data.get("levels") is Dictionary else null
