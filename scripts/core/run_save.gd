class_name RunSave
## 冒险模式一局的存档：user://run.json（docs/plans/adventure-logic.md 3.8，字段见 docs/design/save-data.md）。
## 和进度存档 save.json 分开，只有一份：每个存档点（进入回合、选定天赋、选定事件、事件办完或放弃、选定对手：AdventureRun._save、save_point）覆盖它，"重来"和退出重进都读它，一局结束时删掉。
## 写法沿用 SaveData：先写 .tmp，原文件改名为 .bak，再改名为正式文件；正式文件读不了时读 .bak。
## 读的时候核对版本：格式版本比游戏新，对局状态的版本（RunState.VERSION）和游戏的不一样（旧的不升级，直接作废），
## 或者战斗规则的版本（BattleSim.VERSION）不一样，这一局不能继续，由界面提示后 clear()。
## 数据用宽松的规则：这一局里的卡、天赋、效果牌有认不得的（AdventureRun.unknown）才作废，按来自旧版本（old）提示；只是数值变了的接着打。

const VERSION := 1

## 文件路径；测试和截图改成各自的文件
static var path := "user://run.json"


## 写一个存档点：AdventureRun 的全部状态（to_dict）和"第几次打这个对手"
static func write(run: Dictionary, attempt: int) -> void:
	var data := {"version": VERSION, "battle_version": BattleSim.VERSION, "attempt": attempt, "run": run}
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(data, "\t")):
		push_warning("存档写入失败：%s" % temp)
		return
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	DirAccess.rename_absolute(temp, path)


## 有没有存着的一局（不核对能不能继续）
static func exists() -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


## 存着的一局能不能继续：""（能）、none（没有）、broken（读不了）、newer（来自更新版本的游戏）、
## old（来自旧版本的游戏：对局状态的格式改过，或者有认不得的卡、天赋、效果牌）、rules（战斗规则变了）
static func check() -> String:
	return _load()[0]


## 读出存着的一局（接着打的那个存档点），设定按种子和难度现读；能不能继续先用 check 查，不能时返回 null
static func load_run() -> AdventureRun:
	var loaded := _load()
	if loaded[0] != "":
		return null
	var data: Dictionary = loaded[1]
	var run := AdventureRun.from_dict(data.run, RunConfig.for_adventure(str(data.run.seed).to_int(), data.run.difficulty))
	run.attempt = int(data.attempt)
	run.persist = true
	return run


## 存着的一局的概要（入口的对话框用，不放进 AdventureRun.current）：AdventureRun.summary() 加上"第几次"；不能继续时是 {}
static func summary() -> Dictionary:
	var run := load_run()
	if run == null:
		return {}
	var info := run.summary()
	info.attempt = run.attempt
	return info


## 删掉存档（一局结束、放弃、不能继续时）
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
	var player_version := int(data.run.player.get("version", 0))
	if data.version > VERSION or player_version > RunState.VERSION:
		return ["newer", {}]
	if player_version < RunState.VERSION:
		return ["old", {}]
	if int(data.battle_version) != BattleSim.VERSION:
		return ["rules", {}]
	if AdventureRun.unknown(data.run):
		return ["old", {}]
	return ["", data]


## 读一个存档文件：不存在、不是合法的 JSON、缺字段时返回 null（现在只有版本 1，没有升级代码）
static func _read(file_path: String) -> Variant:
	if not FileAccess.file_exists(file_path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) != OK:
		return null
	var data = json.data
	if not (data is Dictionary and data.get("version") is float and data.version >= 1 and data.get("battle_version") is float
			and data.get("attempt") is float and data.get("run") is Dictionary and data.run.get("player") is Dictionary):
		return null
	data.version = int(data.version)
	return data
