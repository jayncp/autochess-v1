class_name GameSettings
## 玩家设置：默认速度、紧凑模式、下场时拆不拆装备、开发模式、首次打开的对话框选没选"不再弹出"。存在 user://settings.cfg（ConfigFile 文本），改了立刻保存。
## collapsed_view：备战页面（冒险、多人）收起商店后显示什么（COLLAPSED_VIEWS：full 完整对手、foe 商店和对手、cards 更大的牌）；设置文件里没有这一项，当作完整对手。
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
## player_id、player_name、player_avatar：多人里自己是谁（docs/design/versus.md 2.9）：设备的编号（只发给房主，不显示、不能改）、名字、头像
## （角色卡的 id，或者自己有的皮肤的 id）。第一次进多人时由 ensure_player 补上，之前是空的；改了用 set_player。
## join_address：加入房间时上次手动填的地址，照玩家填的写法。
## relay_*：线上服务（docs/design/versus.md 3.7）：中转服务器的地址、端口，自己的体验码（明文存），体验码到期的时间（Unix 秒，每次握手记下，0 是还不知道）。
## 设没设置、过没过期问 relay_state，连的时候用 relay_server。create_mode、join_mode：创建房间、加入房间上次选的是局域网（lan）还是线上（online）；
## 继续上次的房间照 create_mode。

## 战斗速度：战斗中的速度按钮按这个顺序循环，设置里的默认速度也从这里选
const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 5.0, 20.0]
## 收起商店后显示什么，设置里按这个顺序排
const COLLAPSED_VIEWS: Array[String] = ["full", "foe", "cards"]

## 音乐、音效默认的音量
const DEFAULT_VOLUMES := {"music": 60.0, "sfx": 80.0}

const ROOM_MODES: Array[String] = ["lan", "online"]

## 名字最宽多少：一个汉字算 2，一个字母、数字算 1（6 个汉字）
const NAME_WIDTH := 12

## 文件路径；测试里改成测试专用的文件
static var path := "user://settings.cfg"
static var speed := 1.0
static var compact := false
static var split_equip := true
static var collapsed_view := "full"
static var volumes := DEFAULT_VOLUMES.duplicate()
static var sound_on := {"music": true, "sfx": true}
static var dev_mode := false
## 试玩：多人里新开的一局，人机用新策略（VersusBot）；只问 new_bots_on
static var new_bots := false
static var hide_welcome := false
static var notes_seen := ""
static var player_id := ""
static var player_name := ""
static var player_avatar := ""
static var join_address := ""
static var relay_address := ""
static var relay_port := VersusRelay.PORT
static var relay_code := ""
static var relay_expires := 0
static var create_mode := "lan"
static var join_mode := "lan"


## 这个包有没有开发者选项：编辑器里运行（含测试、截图），或者导出的开发版（特性标签 dev）
static func dev_available() -> bool:
	return OS.has_feature("editor") or OS.has_feature("dev")


## 新开的一局用不用新策略的人机：开发模式关着时不用
static func new_bots_on() -> bool:
	return dev_mode and new_bots


static func load() -> void:
	speed = 1.0
	compact = false
	split_equip = true
	collapsed_view = "full"
	volumes = DEFAULT_VOLUMES.duplicate()
	sound_on = {"music": true, "sfx": true}
	dev_mode = false
	new_bots = false
	hide_welcome = false
	notes_seen = ""
	player_id = ""
	player_name = ""
	player_avatar = ""
	join_address = ""
	relay_address = ""
	relay_port = VersusRelay.PORT
	relay_code = ""
	relay_expires = 0
	create_mode = "lan"
	join_mode = "lan"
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
	var saved_bots = file.get_value("dev", "new_bots", new_bots)
	if saved_bots is bool:
		new_bots = saved_bots
	var saved_welcome = file.get_value("welcome", "hide", hide_welcome)
	if saved_welcome is bool:
		hide_welcome = saved_welcome
	var saved_notes = file.get_value("update_notes", "seen", notes_seen)
	if saved_notes is String:
		notes_seen = saved_notes
	var saved_id = file.get_value("player", "id", player_id)
	if saved_id is String:
		player_id = saved_id
	var saved_name = file.get_value("player", "name", player_name)
	if saved_name is String:
		player_name = fit_name(saved_name)
	var saved_avatar = file.get_value("player", "avatar", player_avatar)
	if saved_avatar is String:  # 是不是自己有的由 ensure_player 看：这时进度存档还没读
		player_avatar = saved_avatar
	var saved_address = file.get_value("player", "join_address", join_address)
	if saved_address is String:
		join_address = saved_address
	var saved_relay = file.get_value("online", "address", relay_address)
	var saved_port = file.get_value("online", "port", relay_port)
	if saved_relay is String and saved_port is int and VersusLan.parse(VersusLan.join(saved_relay, saved_port)):
		relay_address = saved_relay
		relay_port = saved_port
	var saved_code = file.get_value("online", "code", relay_code)
	if saved_code is String:
		relay_code = VersusRelay.code_of(saved_code)
	var saved_expires = file.get_value("online", "expires", relay_expires)
	if saved_expires is int and saved_expires >= 0:
		relay_expires = saved_expires
	var saved_create = file.get_value("online", "create_mode", create_mode)
	if saved_create is String and saved_create in ROOM_MODES:
		create_mode = saved_create
	var saved_join = file.get_value("online", "join_mode", join_mode)
	if saved_join is String and saved_join in ROOM_MODES:
		join_mode = saved_join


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
	file.set_value("dev", "new_bots", new_bots)
	file.set_value("welcome", "hide", hide_welcome)
	file.set_value("update_notes", "seen", notes_seen)
	file.set_value("player", "id", player_id)
	file.set_value("player", "name", player_name)
	file.set_value("player", "avatar", player_avatar)
	file.set_value("player", "join_address", join_address)
	file.set_value("online", "address", relay_address)
	file.set_value("online", "port", relay_port)
	file.set_value("online", "code", relay_code)
	file.set_value("online", "expires", relay_expires)
	file.set_value("online", "create_mode", create_mode)
	file.set_value("online", "join_mode", join_mode)
	if file.save(path) != OK:
		push_warning("设置保存失败：%s" % path)


# ---- 线上服务 ----

## 连中转服务用的 {address, port, code}；没设置是 {}
static func relay_server() -> Dictionary:
	if relay_address == "" or relay_code == "":
		return {}
	return {"address": relay_address, "port": relay_port, "code": relay_code}


## none 没设置、ok 能用（没试过的也算）、expired 过期了
static func relay_state() -> String:
	if relay_server().is_empty():
		return "none"
	return "expired" if relay_expires > 0 and relay_expires <= Time.get_unix_time_from_system() else "ok"


## 体验码还有几天（不到一天算一天）；不知道是 0
static func relay_days() -> int:
	return maxi(ceili((relay_expires - Time.get_unix_time_from_system()) / 86400.0), 1) if relay_expires > 0 else 0


static func set_relay(server: Dictionary, expires: int) -> void:
	relay_address = server.address
	relay_port = server.port
	relay_code = server.code
	relay_expires = expires
	save()


## 加入信息里的服务器和记着的不一样：换成它，体验码留着（在那边能不能用、哪天到期还不知道）
static func move_relay(address: String, port: int) -> void:
	if [address, port] != [relay_address, relay_port]:
		set_relay({"address": address, "port": port, "code": relay_code}, 0)


## 每次握手的答复：记着的那个服务器说了哪天到期、过期了就跟着改（部署的人可能延长了）
static func heard_relay(server: Dictionary, error: String, expires := 0) -> void:
	if error == "expired":
		expires = mini(relay_expires if relay_expires > 0 else 1 << 40, int(Time.get_unix_time_from_system()))
	elif error:
		return
	if expires != relay_expires and [relay_address, relay_port, relay_code] == [server.address, server.port, server.code]:
		relay_expires = expires
		save()


# ---- 多人里自己是谁 ----

## 第一次进多人时：没有编号就随机生成一个（16 个字节），名字是"玩家"加 4 位数字，头像随机一张角色卡（不和人机的重）；已经有的不动，
## 戴不了的头像（皮肤没有了、卡没有了）换成随机的
static func ensure_player() -> void:
	var before := [player_id, player_name, player_avatar]
	if player_id == "":
		player_id = Crypto.new().generate_random_bytes(16).hex_encode()
	if player_name == "":
		player_name = String(TranslationServer.translate("ui.versus.default_name")) % randi_range(1000, 9999)
	if not can_wear(player_avatar):
		var bots: Array = RunConfig.load_versus().bots.map(func(b): return b.avatar)
		player_avatar = avatars().filter(func(id): return not id in bots).pick_random()
	if before != [player_id, player_name, player_avatar]:
		save()


## 改名片：名字去掉头尾的空白、超宽的裁掉，空的不改；头像要是自己有的
static func set_player(name: String, avatar: String) -> void:
	var fitted := fit_name(name)
	if fitted:
		player_name = fitted
	if can_wear(avatar):
		player_avatar = avatar
	save()


## 能当头像的：全部角色卡的原画，再加上自己有的皮肤
static func avatars() -> Array:
	var cards := CardDB.all().values().filter(func(c): return c.type == "character" and CardArt.skin_art(c.id, "") != null).map(func(c): return c.id)
	return cards + SkinDB.all().keys().filter(func(id): return SkinDB.owns(id))


static func can_wear(avatar: String) -> bool:
	return SkinDB.owns(avatar) if SkinDB.has(avatar) else CardDB.has(avatar) and CardDB.card(avatar).type == "character"


## 一个名字多宽：汉字这样的宽字算 2，ASCII 算 1
static func name_width(text: String) -> int:
	var width := 0
	for i in text.length():
		width += 1 if text.unicode_at(i) < 0x80 else 2
	return width


## 去掉头尾的空白、看不见的字，超过 NAME_WIDTH 的裁掉
static func fit_name(text: String) -> String:
	var kept := ""
	for i in text.strip_edges().length():
		var c := text.strip_edges()[i]
		if c.unicode_at(0) < 0x20 or c.unicode_at(0) == 0x7f:
			continue
		if name_width(kept + c) > NAME_WIDTH:
			break
		kept += c
	return kept
