class_name GameSettings
## 玩家设置：默认速度、紧凑模式、下场时拆不拆装备、开发模式、首次打开的对话框选没选"不再弹出"。存在 user://settings.cfg（ConfigFile 文本），改了立刻保存。
## collapsed_view：冒险的备战页面收起商店后显示什么（COLLAPSED_VIEWS：foe 对手、cards 更大的牌）；旧的设置文件没有这一项，当作对手。
## volumes（0–100）、sound_on：音乐（music）、音效（sfx）的音量和开关，改了之后调 Audio.apply_settings；旧的设置文件没有这几项，用默认值。
## 静态类，启动时 load() 一次。缺的项用默认值，不认识的项和不合法的值忽略。
## 速度是默认值，每场开战时读，战斗中临时切的不写回；紧凑模式只有一个值（设置里切），闯关布阵、科研模式、战斗共用。
## split_equip：手动从场上移下来的角色（拖到手牌、细看的"回手牌"）拆不拆装备，闯关布阵、冒险的备战页面读它；
## 冒险的对局状态不读设置，由页面传给 RunState.drop（重演才对得上）。
## 开发模式（docs/design/ui.md 6.7）：默认关，设置页面里切；开着时才有调试的入口（冒险的调试控制台、对局记录的
## "从这里开始""接着打"）。要不要显示调试的入口只问 dev_mode；测试、截图脚本里要用调试入口的地方自己打开它。
## 导出的包分两种（just export，见 AGENTS.md 的命令）：玩家版没有开发者选项（dev_available 是 false：设置页面不放开关，
## 设置文件里写着开着也当作关）；开发版（导出预设带特性标签 dev）和在编辑器里运行、测试、截图时有。
## hide_welcome：首次打开的对话框（WelcomeDialog）里选了"不再弹出"；旧的设置文件没有这一项，当作没选过。
## notes_seen：看过的更新公告里最新的一版（UpdateNotes，打开面板就记下）；旧的设置文件没有这一项，当作没看过。

## 战斗速度：战斗中的速度按钮按这个顺序循环，设置里的默认速度也从这里选
const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 5.0, 20.0]
## 收起商店后显示什么，设置里按这个顺序排
const COLLAPSED_VIEWS: Array[String] = ["foe", "cards"]

## 音乐、音效默认的音量
const DEFAULT_VOLUMES := {"music": 60.0, "sfx": 80.0}

## 文件路径；测试里改成测试专用的文件
static var path := "user://settings.cfg"
static var speed := 1.0
static var compact := false
static var split_equip := true
static var collapsed_view := "foe"
static var volumes := DEFAULT_VOLUMES.duplicate()
static var sound_on := {"music": true, "sfx": true}
static var dev_mode := false
static var hide_welcome := false
static var notes_seen := ""


## 这个包有没有开发者选项：编辑器里运行（含测试、截图），或者导出的开发版（特性标签 dev）
static func dev_available() -> bool:
	return OS.has_feature("editor") or OS.has_feature("dev")


static func load() -> void:
	speed = 1.0
	compact = false
	split_equip = true
	collapsed_view = "foe"
	volumes = DEFAULT_VOLUMES.duplicate()
	sound_on = {"music": true, "sfx": true}
	dev_mode = false
	hide_welcome = false
	notes_seen = ""
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	var saved_speed = file.get_value("battle", "speed", speed)
	if (saved_speed is float or saved_speed is int) and float(saved_speed) in SPEEDS:
		speed = float(saved_speed)
	var saved_compact = file.get_value("board", "compact", compact)
	if saved_compact is bool:
		compact = saved_compact
	var saved_split = file.get_value("board", "split_equip", split_equip)
	if saved_split is bool:
		split_equip = saved_split
	var saved_view = file.get_value("board", "collapsed_view", collapsed_view)
	if saved_view is String and saved_view in COLLAPSED_VIEWS:
		collapsed_view = saved_view
	for which in volumes:
		var saved_volume = file.get_value("audio", which, volumes[which])
		if (saved_volume is float or saved_volume is int) and saved_volume >= 0 and saved_volume <= 100:
			volumes[which] = float(saved_volume)
		var saved_on = file.get_value("audio", which + "_on", sound_on[which])
		if saved_on is bool:
			sound_on[which] = saved_on
	var saved_dev = file.get_value("dev", "dev_mode", dev_mode)
	if saved_dev is bool:
		dev_mode = saved_dev and dev_available()
	var saved_welcome = file.get_value("welcome", "hide", hide_welcome)
	if saved_welcome is bool:
		hide_welcome = saved_welcome
	var saved_notes = file.get_value("update_notes", "seen", notes_seen)
	if saved_notes is String:
		notes_seen = saved_notes


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("battle", "speed", speed)
	file.set_value("board", "compact", compact)
	file.set_value("board", "split_equip", split_equip)
	file.set_value("board", "collapsed_view", collapsed_view)
	for which in volumes:
		file.set_value("audio", which, volumes[which])
		file.set_value("audio", which + "_on", sound_on[which])
	file.set_value("dev", "dev_mode", dev_mode)
	file.set_value("welcome", "hide", hide_welcome)
	file.set_value("update_notes", "seen", notes_seen)
	if file.save(path) != OK:
		push_warning("设置保存失败：%s" % path)
