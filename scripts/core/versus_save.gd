class_name VersusSave
## 多人的存档：user://versus.json（规则见 docs/plans/multiplayer.md 2.9，字段见 docs/design/save-data.md）。
## 房主那边一份：每个回合开始的事做完之后（拍卖之前）覆盖它，座位换了人只改"谁坐哪"那一段，打完了删掉。
## 写法、读的时候核对的规则同 RunSave：先写 .tmp、留 .bak；版本不一样、有认不得的 id 就作废。

const VERSION := 1

## 文件路径；测试改成各自的文件
static var path := "user://versus.json"


## 写一次：VersusRun 的 snapshot
static func write(run: Dictionary) -> void:
	var data := {"version": VERSION, "state_version": RunState.VERSION, "battle_version": BattleSim.VERSION, "run": run}
	JsonIO.write(path, JSON.stringify(data, "\t").to_utf8_buffer(), true)


static func exists() -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


## 能不能接着打：""（能）、none、broken、newer、old、rules（同 RunSave.check）
static func check() -> String:
	return _load()[0]


## 读出存着的一局，停在这一回合的开头（VersusRun.begin 接着走）；不能接着打时是 null
static func load_run(battle_seconds: Callable) -> VersusRun:
	var loaded := _load()
	if loaded[0] != "":
		return null
	var run := VersusRun.from_dict(loaded[1].run, battle_seconds)
	run.persist = true
	return run


## 存着的一局的概要（多人的入口写"继续上次的房间"）：第几回合、每个座位 {avatar, bot, alive}；不能接着打时是 {}
static func summary() -> Dictionary:
	var loaded := _load()
	if loaded[0] != "":
		return {}
	var run: Dictionary = loaded[1].run
	return {"turn": int(run.turn), "seats": range(run.people.size()).map(func(i):
		return {"avatar": run.people[i].avatar, "bot": run.people[i].who == "", "alive": run.seats[i].alive})}


static func clear() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


## [原因, 数据]：先读正式文件，读不了读备份
static func _load() -> Array:
	if not exists():
		return ["none", {}]
	var data = _read(path)
	if data == null:
		data = _read(path + ".bak")
	if data == null:
		return ["broken", {}]
	if data.version > VERSION or data.state_version > RunState.VERSION:
		return ["newer", {}]
	if data.version < VERSION or data.state_version < RunState.VERSION:
		return ["old", {}]
	if int(data.battle_version) != BattleSim.VERSION:
		return ["rules", {}]
	return ["old", {}] if VersusRun.unknown(data.run) else ["", data]


static func _read(file_path: String) -> Variant:
	var data = JsonIO.read_versioned(file_path)
	if data == null or not (data.get("battle_version") is float and data.get("state_version") is float and data.get("run") is Dictionary):
		return null
	return data
