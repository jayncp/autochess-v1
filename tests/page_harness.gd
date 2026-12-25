extends RefCounted
## 页面测试共用的（截图 tests/tools/capture*.gd 也用）：入口（run_tests.gd）给的 SceneTree，失败记在入口的那一份里（和别的页面测试的按发生的先后排），等帧，
## 鼠标的点击，拖动和亮着的区域，单人模式的选择框、开一局进备战页面、冒险的战斗打完，能点开细看的头像，换对局记录的目录。
## 各页面测试的入口叫 run_all。

const Harness := preload("res://tests/battle_harness.gd")
const TestFiles := preload("res://tests/test_files.gd")

## 入口（run_tests.gd，SceneTree）：等帧、计时器、根节点都问它
var runner
## 入口的那一份失败
var failures: Array[String]
## 失败信息的前缀，各页面测试的 _init 给
var _prefix: String
var _dir_before := ""


func _init(test_runner, prefix := "") -> void:
	runner = test_runner
	# 截图（tests/tools/capture.gd）也用这些搭页面的写法，它没有失败要记
	if "failures" in test_runner:
		failures = test_runner.failures
	_prefix = prefix


func _fail(text: String) -> void:
	failures.append(_prefix + text)


func _frames(n: int) -> void:
	for i in n:
		await runner.process_frame


## 从这里开始听：清掉放过的音效的记录和节流
func _listen() -> void:
	Audio.recent.clear()
	Audio._last.clear()


## 从 _listen 起放过的音效正好是这几个（按先后）
func _expect_heard(ids: Array, label: String) -> void:
	if Array(Audio.recent) != ids:
		_fail("%s：应放 %s，实际 %s" % [label, ids, Audio.recent])


## 鼠标左键按下（pressed）或松开的一下，指针在 at（全局坐标）
func _left(pressed: bool, at := Vector2.ZERO) -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.global_position = at
	return click


## 点一下（在中间按下、松开），发给控件的 gui_input 信号（头像这类接信号处理点击的）
func _tap(control: Control) -> void:
	for pressed in [true, false]:
		control.gui_input.emit(_left(pressed, control.get_global_rect().get_center()))


## 点一下一块能点的底板（TilePanel，自己的 _gui_input 处理点击）：在中间按下、松开
func _click_tile(tile: TilePanel) -> void:
	for pressed in [true, false]:
		tile._gui_input(_left(pressed, tile.get_global_rect().get_center()))


## 示例关卡（拿掉了的猪突猛进）：7 个卡位、手牌多、带装备，不按顺序解锁、没有开场的框；布阵的交互规则和截图用它，
## 临时加进 LevelDB（解谜关那一组），用完拿掉
const SAMPLE_LEVEL := {"id": "sample", "group": "puzzle", "enemy": [["porcupine", "venom_sac"], ["porcupine", "venom_fang"],
	["porcupine", "riot_helmet"], ["porcupine", "iron_sword"]], "hand": ["vulture", "maneater", "half_elf", "tiger_man", "war_banner", "spiked_gauntlet"]}
var _sample_names: Translation


func _add_sample_level() -> void:
	LevelDB.all()[SAMPLE_LEVEL.id] = SAMPLE_LEVEL.duplicate(true)
	_sample_names = Translation.new()
	_sample_names.locale = "zh_CN"
	_sample_names.add_message("level." + SAMPLE_LEVEL.id, "示例关卡")
	TranslationServer.add_translation(_sample_names)


func _remove_sample_level() -> void:
	LevelDB.all().erase(SAMPLE_LEVEL.id)
	TranslationServer.remove_translation(_sample_names)


## 拖：按下、移到 at、松开（走拖动层的区域，不经过鼠标）
func _drag(board: BoardDrag, card: Node, at: Vector2) -> void:
	board.start_drag(card)
	board.drag_to(at)
	board.finish_drag()


## 商店摆上指定的牌（先把原来的放回牌库，再从牌库拿出），张数守恒；ids 里 "" 是空位
func _stock_shop(state: RunState, ids: Array) -> void:
	for id in state.shop:
		if id != "":
			state.pool.put(id)
	for id in ids:
		if id != "":
			state.pool.take(id)
	state.shop = ids.duplicate()


## 拖动层里亮着的区域和动作名：卡位按在 slots 里的序号，一排按 target（"hand"、"remove"、"sell"）；不画的区域（原来的卡位）、
## 能插入的缝（_gaps）不算
func _lit_zones(board: BoardDrag, slots: Array) -> Dictionary:
	var got := {}
	for zone in board.layer.zones:
		if not zone.style in ["", "gap"]:
			got[slots.find(zone.target) if zone.target is CardSlot else zone.target] = zone.label
	return got


## 拖动层里能插入的缝：每条是 k（插到第 k 个卡位前面）；有几排时（科研模式）是 [哪一排的 side, k]
func _gaps(board: BoardDrag) -> Array:
	return board.layer.zones.filter(func(zone): return zone.style == "gap").map(func(zone):
		return [zone.target.row.side, zone.target.insert] if zone.target.row.has("side") else zone.target.insert)


## 第 k 条缝（插到第 k 个卡位前面，slots 是那一排的卡位）上的一点：缝本身的正中；edge 为真时是第 k 格左边那一小条
## （缝隙区里、卡牌的边缘）
func _gap_at(board: BoardDrag, slots: Array, k: int, edge := false) -> Vector2:
	var right: Rect2 = board.slot_rect(slots[k])
	if edge:
		return Vector2(right.position.x + 6, right.get_center().y)
	var gap: float = board.slot_rect(slots[1]).position.x - board.slot_rect(slots[0]).end.x
	return Vector2(right.position.x - gap / 2, right.get_center().y)


## 拖着的牌停在 at 等牌滑开（多等一点，停顿的计时器到点）
func _dwell(board: BoardDrag, at: Vector2) -> void:
	board.drag_to(at)
	await runner.create_timer(BoardDrag.INSERT_DELAY + 0.1).timeout


## 主菜单点"单人模式"，返回弹出来的选择框（SoloSelect）
func _solo_box(manager: Node) -> SoloSelect:
	manager.get_node("MenuScene")._on_single_mode_pressed()
	var boxes := manager.find_children("*", "SoloSelect", true, false)
	return boxes[-1] if boxes else null


## 单人模式的选择框里点冒险的按钮（Start、Continue、NewRun；存着的一局能继续时 NewRun 还要确认，confirm 为真时点"放弃并开始"）；
## 开新的一局的（Start、NewRun）接着在选难度的一层里选 difficulty
func _press_adventure(manager: Node, button: String, confirm := false, difficulty := "easy") -> void:
	var box := _solo_box(manager)
	box.find_child(button, true, false).pressed.emit()
	if confirm:
		await _frames(1)
		for dialog in box.find_children("*", "Dialog", true, false):
			dialog._close(true)
	await _frames(1)
	if button != "Continue":
		await _choose_difficulty(manager, difficulty)
	await _frames(3)


## 选难度的一层（最上面那个 DifficultySelect）里点一档；没有这一层时什么都不做
func _choose_difficulty(manager: Node, difficulty := "easy") -> void:
	var boxes := manager.find_children("*", "DifficultySelect", true, false)
	if boxes:
		boxes[-1].find_child(difficulty.capitalize(), true, false).pressed.emit()
	await _frames(3)


## 冒险模式的战斗：开始、跳过，打完点结束时的一个按钮（名字是翻译 key 的最后一段：Continue、Rewind、Retry、End；
## End 的确认框点确定）；返回胜负，找不到这个按钮是 -1
func _finish_battle(manager: Node, button: String) -> int:
	await _frames(2)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	battle_manager._on_skip_button_pressed()
	while battle_manager.winner == 0:
		await runner.process_frame
	var winner: int = battle_manager.winner
	var ui: Node = manager.get_node("main")
	var found: Node = ui._buttons.find_child(button, true, false)
	if found == null:
		return -1
	found.pressed.emit()
	await _frames(1)
	if is_instance_valid(ui):
		for dialog in ui.find_children("*", "Dialog", true, false):
			dialog._close(true)
	await _frames(3)
	return winner


## 战斗的结果画面上看得见的字和按钮（字、灰不灰、在哪）、卡包和图标：回放前后比
func _result_look(ui: Node) -> Array:
	var look := [ui._mark.visible, ui._reward.visible, ui._reward.get_meta("lost", false), ui._gold.visible]
	for node in ui.get_node("%StatusBox").find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button):
			look.append([node.text, node is Button and node.disabled, node.get_global_rect()])
	return look


## 停在结果画面上时点两次"回放"（一次停在 5×）：直接从头播（没有"开始战斗"），速度接着用、能切，跳过之后结果画面和之前一样、
## 不弹获得皮肤的提示，场景里的胜负和重算的一样
func _replay_twice(manager: Node, label: String) -> void:
	await _frames(2)  # 结果刚摆出来，等排版
	for speed in [5.0, 1.0]:
		var ui: Node = manager.get_node("main")
		ui.get_node("battle_manager").battle_speed = speed
		var before := _result_look(ui)
		_listen()
		var button: Button = ui.find_child("Replay", true, false)
		if not button.is_visible_in_tree():
			_fail("%s：结果画面上应有“回放”" % label)
			return
		button.pressed.emit()
		await _frames(3)
		ui = manager.get_node("main")
		var battle_manager: Node = ui.get_node("battle_manager")
		var music := Audio.current
		if manager.find_children("battle_manager", "", true, false).size() != 1 or battle_manager.winner != 0 or not battle_manager.is_pre_battle \
				or ui.get_node("%StartButton").visible or button == ui.find_child("Replay", true, false):
			_fail("%s：回放应重新开始播、不停在“开始战斗”" % label)
		if battle_manager.battle_speed != speed or not ui.get_node("Controls").visible or ui.get_node("%SpeedButton").disabled or ui.get_node("%SkipButton").disabled:
			_fail("%s：回放沿用当前的速度 %s×、能切速度和跳过，实际 %s×" % [label, speed, battle_manager.battle_speed])
		battle_manager._on_skip_button_pressed()
		await _frames(3)
		_check_replay(battle_manager, "smoke-replay")
		var sound: String = SoundRules.result(battle_manager.winner)[0]
		if music != "battle" or Audio.current != "" or Audio.recent.count(sound) != 1:
			_fail("%s：回放时放战斗的音乐，结束时停掉、照样放一次胜负，实际 %s、%s、%s" % [label, music, Audio.current, Audio.recent])
		if _result_look(ui) != before or not ui.find_children("*", "SkinGain", true, false).is_empty():
			_fail("%s：回放之后结果画面应和之前一样：%s，之前 %s" % [label, _result_look(ui), before])


## 左上角的返回离安全区的左边、右上角的齿轮离右边都是 GameMenu.GEAR_INSET.x，两个上边对齐（docs/design/ui.md 第 4 节）；没有齿轮的页面（设置）只看返回
func _check_corners(page: Control, back: Control, label: String) -> void:
	var safe := SafeArea.rect(page.get_viewport())
	var left := back.get_global_rect().position.x - safe.position.x
	if not is_equal_approx(left, GameMenu.GEAR_INSET.x):
		_fail("%s的返回应离左边 %d，实际 %s" % [label, GameMenu.GEAR_INSET.x, left])
	var gear := page.get_node_or_null("Gear") as Control
	if gear == null:
		return
	var right := safe.end.x - gear.get_global_rect().end.x
	if not is_equal_approx(right, GameMenu.GEAR_INSET.x) or not is_equal_approx(back.get_global_rect().position.y, gear.get_global_rect().position.y):
		_fail("%s的齿轮应离右边 %d、和返回上边对齐，实际离右边 %s，上边 %s / %s" % [label, GameMenu.GEAR_INSET.x, right,
			back.get_global_rect().position.y, gear.get_global_rect().position.y])


## 能点开细看的头像（UnitPortrait.unit，带着 unit 的标记）
func _units_in(node: Node) -> Array:
	return node.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("unit"))


## 点一下头像（按下、松开）：打开的细看面板（在 page 里找；没打开是 null）
func _tap_unit(portrait: Control, page: Node) -> CardDetail:
	_tap(portrait)
	var details := page.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
	return details[0] if details.size() == 1 else null


## 头像点开的细看面板对不对：角色带着装备、标签是记着的（认得的）
func _unit_detail_ok(detail: CardDetail, unit: Array) -> bool:
	var tags := {"card": unit[2] if unit.size() > 2 else [], "equip": unit[3] if unit.size() > 3 else []}
	return detail != null and [detail.card_id, detail.equip_id, detail.tags] == [unit[0], unit[1], tags]


## 对局记录换到这个进程的临时目录下的 dir 里（原来的目录记下，_restore_records 换回去）
func _use_records(dir: String) -> void:
	_dir_before = RunRecord.dir
	RunRecord.dir = TestFiles.path(dir)


func _restore_records() -> void:
	RunRecord.dir = _dir_before


## 细看面板打开后紧接着在同一位置再点一下（双击的第二下）
func _second_tap(detail: CardDetail) -> void:
	detail._input(_left(true))


## 拖动层里亮着的区域和动作名应是 expect（卡位按在 slots 里的序号，一排按 target）
func _expect_zones(board: Node, slots: Array, expect: Dictionary, label: String) -> void:
	if board.layer == null:
		failures.append("[smoke-drag] %s：没有打开拖动层" % label)
		return
	var got := _lit_zones(board, slots)
	if got != expect:
		failures.append("[smoke-drag] %s：期望 %s，实际 %s" % [label, expect, got])


## 紧凑模式：设置里的值和页面的布局（队列是不是紧凑卡）
func _expect_compact(scene: Node, on: bool, label: String) -> void:
	var board: Node = scene.get_node("advanced_card_manager") if scene.has_node("advanced_card_manager") else scene.get_node("board")
	if GameSettings.compact != on or board.lineup_look[1] != on:
		failures.append("[smoke-compact] %s：紧凑模式应是 %s，实际设置 %s、队列 %s" % [label, on, GameSettings.compact, board.lineup_look[1]])


## 从页面的齿轮菜单打开设置切紧凑模式：立刻存进设置文件；关掉设置时页面按新的值重新布局，再关掉菜单。
## 齿轮菜单里没有紧凑模式
func _toggle_compact(page: Node) -> void:
	var menu: GameMenu = page.open_menu()
	if menu.find_child("Compact", true, false) != null:
		failures.append("[smoke-compact] %s 的齿轮菜单里不应有紧凑模式（在设置里）" % page.name)
	var layer := menu.open_settings()
	var item: CheckButton = layer.find_child("Compact", true, false)
	if item == null:
		failures.append("[smoke-compact] 设置里应有紧凑模式的开关")
	else:
		var on := not GameSettings.compact
		item.button_pressed = on
		GameSettings.load()
		if GameSettings.compact != on:
			failures.append("[smoke-compact] 设置里切了紧凑模式应立刻存进设置文件")
	layer.close()
	await _frames(1)
	menu.close()
	await _frames(1)


## 模拟玩家点击：开始战斗 → 跳过 → 等结束 → 返回；开战速度是默认值，速度按钮按顺序循环。返回胜负
func _play_battle_and_return(manager: Node) -> int:
	await _frames(2)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	if battle_manager.battle_speed != GameSettings.speed:
		failures.append("[smoke-battle] 开战速度应是默认的 %s×，实际 %s×" % [GameSettings.speed, battle_manager.battle_speed])
	# 默认速度在上面的设置里改成了 0.5×；按一圈速度按钮回到 0.5×
	var speed_button: Button = manager.get_node("main/Controls/SpeedButton")
	var shown: Array[String] = []
	for i in GameSettings.SPEEDS.size():
		battle_manager._on_speed_button_pressed()
		shown.append(speed_button.text)
	if shown != ["1×", "2×", "5×", "20×", "0.5×"] or battle_manager.battle_speed != 0.5:
		failures.append("[smoke-battle] 速度按钮应按 1×、2×、5×、20×、0.5× 循环，实际 %s" % [shown])
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	battle_manager._on_skip_button_pressed()
	while battle_manager.winner == 0:
		await runner.process_frame
	_check_replay(battle_manager, "smoke-battle")
	var winner: int = battle_manager.winner
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	return winner


## 场景里显示的胜负和双方幸存单位的战力，应与 BattleSim 的结果一致
func _check_replay(battle_manager: Node, label: String) -> void:
	var lineups: Dictionary = battle_manager.get_parent().options.lineups
	var expected := Harness.run(lineups[1], lineups[2])
	var shown := {"winner": battle_manager.winner}
	for side in [1, 2]:
		shown["p%d" % side] = battle_manager.player_battle_fields[side].map(func(card): return [card.card_id, card.face.live.strength])
	if not Harness.same(shown, expected):
		failures.append("[%s] 场景显示 %s，BattleSim 结果 %s" % [label, shown, Harness.outcome(expected)])
	# 技能在战斗中会变（获得、清除、改数值、复制、庇护消耗）：幸存的卡显示的技能和 BattleSim 结束时一样
	var sim := BattleSim.new(lineups[1], lineups[2])
	sim.run()
	for side in [1, 2]:
		var cards: Array = battle_manager.player_battle_fields[side]
		for n in mini(cards.size(), sim.fields[side].size()):
			var live: Dictionary = cards[n].face.live
			var unit = sim.fields[side][n]
			if live.base_skills != unit.base_skills or live.special_skills != unit.special_skills:
				failures.append("[%s] %s 显示的技能 %s %s，BattleSim 是 %s %s" % [label, unit.uid, live.base_skills, live.special_skills,
					unit.base_skills, unit.special_skills])
	# 中间一带显示胜负（我方是下面一排，即 p2）
	var result: String = battle_manager.get_parent().get_node("%Result").text
	var word: String = tr({1: "ui.battle.lose", 2: "ui.battle.win", 3: "ui.battle.draw"}[expected.winner])
	if result != word:
		failures.append("[%s] 应显示%s，实际 %s" % [label, word, result])
	# 点卡查看：大卡和场上的一样（当前战斗力）
	var survivors: Array = battle_manager.player_battle_fields[1] + battle_manager.player_battle_fields[2]
	if not survivors.is_empty():
		var detail: CardDetail = battle_manager.get_node("../cards").open_detail(survivors[0])
		var big: CardFace = detail.find_children("*", "CardFace", true, false)[0]
		if big.live.strength != survivors[0].face.live.strength:
			failures.append("[%s] 点卡查看的战斗力 %s，场上 %s" % [label, big.live.strength, survivors[0].face.live.strength])
		detail.free()
