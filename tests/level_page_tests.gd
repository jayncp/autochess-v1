extends "res://tests/page_harness.gd"
## 闯关的冒烟检查：关卡选择（标签页、教学关按顺序解锁：压暗、锁、点了抖一下；开发模式下都能打；同时只展开一个、点头像细看）、
## 布阵的交互规则（拖动的区域和动作名、取消、互换、松在别处弹回、拖回手牌按松手的位置排进去并拆开、手牌换顺序、被换下来的牌回到
## 原来的位置、整理手牌）、布阵的细看面板（上场、拆开、回手牌、卸下装备、双击）、
## 手牌的排法（8 张、12 张）、悬停（这几项用示例关卡 SAMPLE_LEVEL：7 个卡位、带装备）；
## 教学关从第一关按顺序打到第十关（开场的框、再看的按钮、输了不记、"再试一次"、通关给钻石、"下一关""关卡选择"、第十关的皮肤和"去图鉴看看"）；
## 设置里清除闯关记录。
## 由 smoke_tests.gd 的冒烟流程调用。

## 教学关能打赢的摆法（docs/design/levels.md 里每关的第一个解），按关卡的顺序
const WINNING := [
	[["sludge", ""], ["soldier", ""], ["soldier", ""]],
	[["angel", ""], ["butterfly", ""], ["tiger", ""]],
	[["soldier", ""], ["soldier", ""], ["tiger", "lionheart"]],
	[["shield_guard", ""], ["paladin", ""], ["tiger", ""]],
	[["sludge", ""], ["maneater", ""], ["soldier", ""]],
	[["pixie", ""], ["wisp", ""], ["fey_tiger", ""]],
	[["paladin", ""], ["tiger", "venom_fang"], ["soldier", ""]],
	[["paladin", ""], ["shield_guard", ""], ["ninja", ""]],
	[["soldier", ""], ["soldier", ""], ["captain", ""]],
	[["shield_guard", ""], ["sludge", ""], ["maneater", ""], ["fey_tiger", "venom_fang"]],
]
## 第一关赢不了的摆法（两个士兵打头，打平）
const LOSING := [["soldier", ""], ["soldier", ""], ["sludge", ""]]


func run_all(manager: Node) -> void:
	GameSettings.dev_mode = false
	await _open_levels(manager)
	await _check_level_select(manager)
	# 布阵的交互规则：示例关卡（7 个卡位、带装备）
	_add_sample_level()
	manager.current_scene.enter_level(SAMPLE_LEVEL.id)
	await runner.create_timer(0.3).timeout  # 等手牌入场动画
	if not manager.current_scene.find_children("*", "LevelIntro", true, false).is_empty():
		_fail("[smoke-levels] 没有开场文字的关不弹开场的框")
	await _check_lineup_rules(manager)
	await _check_hand_order(manager.current_scene)
	await _check_insert(manager.current_scene)
	await _check_setup_detail(manager.current_scene)
	_check_hand(manager.current_scene)
	await _check_hover(manager.current_scene)
	manager.current_scene._on_back_button_pressed()
	await _frames(2)
	_remove_sample_level()
	await _play_tutorial(manager)

	# 设置：清除闯关记录（确认框点"确定"），关卡选择不再显示已通关，教学关又只有第一关能打
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(2)
	var settings: Node = manager.current_scene
	settings.clear_records()
	await _frames(1)
	var dialogs := settings.find_children("*", "Dialog", true, false)
	if dialogs.size() == 1:
		dialogs[0]._close(true)
	else:
		failures.append("[smoke-settings] 清除闯关记录应弹确认框")
	await _frames(1)
	if LevelDB.all().keys().any(func(id): return SaveData.is_cleared(id)) or not settings._clear.disabled:
		failures.append("[smoke-settings] 清除后不应还有通关记录")
	settings._on_back_button_pressed()
	await _frames(2)
	await _open_levels(manager)
	_check_cleared_tiles(manager.current_scene, "清除之后")
	var locked: Array = manager.current_scene.find_children("*", "LevelTile", true, false).map(func(t): return t.locked)
	if locked != LevelDB.in_group("tutorial").map(func(id): return id != LevelDB.in_group("tutorial")[0]):
		failures.append("[smoke-records] 清除之后教学关又只有第一关能打，实际 %s" % [locked])
	manager.current_scene._on_back_button_pressed()
	await _frames(2)
	for box in manager.find_children("*", "SoloSelect", true, false):
		box.close()
	await _frames(1)
	# 后面的图鉴测试从一张皮肤都没有开始
	SaveData.remove_skin("elf_princess.uniform")


## 关卡选择：标签页（教学关选中、写关数，解谜关还没有关卡、灰着写"即将开放"）；教学关只有第一关能打，别的压暗、有锁，
## 点了抖一下、不展开不进去；开发模式下都能打。同时只展开一个关卡，详情里是它的敌方阵容
func _check_level_select(manager: Node) -> void:
	var select: Node = manager.current_scene
	_check_corners(select, select.get_node("Head/BackButton"), "[smoke-levels] 关卡选择")
	var ids := LevelDB.in_group("tutorial")
	var tabs: Array = select.get_node("Tabs").get_children().map(func(t): return [t.button_pressed, t.disabled, t.note])
	if tabs != [[true, false, str(ids.size())], [false, true, tr("ui.level_select.coming")]]:
		_fail("[smoke-levels] 标签页应是教学关（选中、%d 关）、解谜关（灰着、即将开放），实际 %s" % [ids.size(), tabs])
	var tiles: Array = select.find_children("*", "LevelTile", true, false)
	var locked := tiles.map(func(t): return t.locked)
	if locked != ids.map(func(id): return id != ids[0]):
		_fail("[smoke-levels] 一关都没通关时只有第一关能打，实际 %s" % [locked])
	tiles[1]._pressed()
	select.toggle_level(ids[1])
	select.enter_level(ids[1])
	await _frames(1)
	if not tiles[1].has_meta("shake") or manager.current_scene != select or not select.find_children("*", "UnitPortrait", true, false).is_empty():
		_fail("[smoke-levels] 点还不能打的关应抖一下，不展开、不进去")
	GameSettings.dev_mode = true
	select._rebuild()
	if select.find_children("*", "LevelTile", true, false).any(func(t): return t.locked):
		_fail("[smoke-levels] 开发模式下都能打")
	for id in [ids[0], ids[-1]]:
		select.toggle_level(id)
		var portraits := select.find_children("*", "UnitPortrait", true, false)
		if portraits.size() != LevelDB.level(id).enemy.size():
			_fail("[smoke-levels] 展开 %s 应显示 %d 个敌方单位，实际 %d 个" % [id, LevelDB.level(id).enemy.size(), portraits.size()])
	# 点头像（按下又松开）：细看面板是这个单位（带装备的是合起来的）；点装备圈是单独的装备
	var portrait: UnitPortrait = select.find_children("*", "UnitPortrait", true, false).filter(func(u): return u.ring != null)[0]
	for target in [[portrait.head, portrait.card_id, portrait.equip_id], [portrait.ring, "", portrait.equip_id]]:
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			target[0].gui_input.emit(click)
		var details := select.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
		if details.size() != 1 or [details[0].card_id, details[0].equip_id] != [target[1], target[2]]:
			_fail("[smoke-levels] 点头像或装备圈应打开 %s" % [target.slice(1)])
		for detail in details:
			detail.close()
	select.toggle_level(ids[-1])
	if not select.find_children("*", "UnitPortrait", true, false).is_empty():
		_fail("[smoke-levels] 再点一次应该收起详情")
	GameSettings.dev_mode = false
	select._rebuild()


## 教学关从第一关按顺序打到第十关（开发模式关着）：每关进来先弹开场的框（这一关的文字、说明的条数），"开始"关掉；
## 第一关试关卡名旁边的按钮（再打开，Esc 关掉），先输一次（不记通关、结果没有钻石、第二关还不能打；按钮是"再试一次""关卡选择"，
## "再试一次"回到布阵、阵容留着）。摆上能赢的摆法打赢：记通关、结果带"钻石 +1"、存档多 1 个钻石、下一关能打；按钮是"下一关""关卡选择"：
## 单数关点"下一关"直接进下一关的布阵，双数关点"关卡选择"再从那里进；第十关只有"关卡选择"。紧凑模式在设置里切（从布阵的齿轮菜单打开），
## 进下一关还是切过的。第一关再打赢一次不再给钻石。第十关打完弹获得皮肤的提示（精灵公主-校服，没换上），"去图鉴看看"进图鉴的皮肤分区、
## 停在这张皮肤上
func _play_tutorial(manager: Node) -> void:
	var ids := LevelDB.in_group("tutorial")
	for i in ids.size():
		var id: String = ids[i]
		var label := "第 %d 关" % (i + 1)
		# 上一关点了"下一关"的已经在这一关的布阵里
		if manager.current_scene.get("level_id") != id:
			manager.current_scene.enter_level(id)
		await runner.create_timer(0.3).timeout
		var setup: Node = manager.current_scene
		await _check_intro(setup, id, label)
		if i == 0:
			setup.get_node("Title/NameRow/Intro").pressed.emit()
			await _frames(1)
			if not Modal.top(runner) is LevelIntro:
				_fail("[smoke-tutorial] 关卡名旁边的按钮应再打开开场的框")
			manager.back()
			await _frames(1)
			if Modal.top(runner) != null:
				_fail("[smoke-tutorial] Esc 应关掉开场的框")
			_lineup(setup, LOSING)
			var lost := await _fight(manager)
			if lost[0] == 2 or lost[1] or SaveData.is_cleared(id) or LevelDB.is_unlocked(ids[1]):
				_fail("[smoke-tutorial] 第一关没打赢：不记通关、没有钻石、第二关还不能打，实际 %s" % [lost])
			if _ending_buttons(manager) != ["Retry", "LevelSelect"]:
				_fail("[smoke-tutorial] 输了的按钮应是“再试一次”“关卡选择”，实际 %s" % [_ending_buttons(manager)])
			var kept: Array = setup.lineup()
			await _press_ending(manager, "Retry")
			if manager.has_node("main") or manager.current_scene != setup or not setup.visible or setup.lineup() != kept:
				_fail("[smoke-tutorial] “再试一次”应回到布阵、阵容留着")
			_clear_lineup(setup)
		_expect_compact(setup, GameSettings.compact, "进入构筑阶段")
		var column: Rect2 = setup.get_node("RightColumn").get_rect()
		if setup.get_node("player_hand")._top < column.end.y:
			_fail("[smoke-layout] 紧凑模式下手牌（顶边 %d）压住了右列（底边 %d）" % [setup.get_node("player_hand")._top, column.end.y])
		_lineup(setup, WINNING[i])
		await _toggle_compact(setup)
		var compact_now := GameSettings.compact
		var diamonds := SaveData.diamonds()
		var result := await _fight(manager)
		var expect := [2, "+1", true, diamonds + 1, i == ids.size() - 1]
		var got := [result[0], result[1], SaveData.is_cleared(id), SaveData.diamonds(), result[2] != null]
		if got != expect:
			_fail("[smoke-tutorial] %s：胜负、结果的钻石、通关、存档的钻石、获得皮肤的提示应是 %s，实际 %s" % [label, expect, got])
		if i == 0:
			await _replay_twice(manager, "[smoke-tutorial] 第一次通关")
			if SaveData.diamonds() != diamonds + 1:
				_fail("[smoke-tutorial] 回放之后不应多给钻石，实际 %d → %d" % [diamonds, SaveData.diamonds()])
		if i < ids.size() - 1:
			if _ending_buttons(manager) != ["NextLevel", "LevelSelect"]:
				_fail("[smoke-tutorial] %s打赢了的按钮应是“下一关”“关卡选择”，实际 %s" % [label, _ending_buttons(manager)])
			if i % 2 == 0:
				await _press_ending(manager, "NextLevel")
				if manager.has_node("main") or manager.current_scene.get("level_id") != ids[i + 1]:
					_fail("[smoke-tutorial] %s“下一关”应进第 %d 关的布阵" % [label, i + 2])
				else:
					_expect_compact(manager.current_scene, compact_now, "进下一关的布阵")
			else:
				await _press_ending(manager, "LevelSelect")
				var tiles: Array = manager.current_scene.find_children("*", "LevelTile", true, false)
				if manager.has_node("main") or tiles.size() != ids.size() or tiles[i + 1].locked:
					_fail("[smoke-tutorial] %s“关卡选择”应回到关卡选择、下一关能打" % label)
			continue
		# 第十关：这一组的最后一关没有"下一关"；获得皮肤的提示里"去图鉴看看"
		if _ending_buttons(manager) != ["LevelSelect"]:
			_fail("[smoke-tutorial] 最后一关打赢了只有“关卡选择”，实际 %s" % [_ending_buttons(manager)])
		var gain: SkinGain = result[2]
		if gain == null or gain.skins != ["elf_princess.uniform"] or SkinDB.using("elf_princess") != "":
			_fail("[smoke-tutorial] 十关都通关应发精灵公主-校服、不自动换上")
			return
		gain.find_child("ToBook", true, false).pressed.emit()
		await _frames(3)
		var book: Node = manager.current_scene
		var details := book.find_children("*", "CardDetail", true, false)
		if manager.has_node("main") or not book.has_method("open_skin") or details.size() != 1 or details[0].shown_skin() != "elf_princess.uniform":
			_fail("[smoke-tutorial] “去图鉴看看”应关掉战斗、进图鉴、停在精灵公主-校服上")
		for detail in details:
			detail.close()
		book._on_back_button_pressed()
		await _frames(2)
	# 第一关再打赢一次：不再给钻石
	await _open_levels(manager)
	_check_cleared_tiles(manager.current_scene, "打完之后")
	manager.current_scene.enter_level(ids[0])
	await runner.create_timer(0.3).timeout
	for intro in manager.current_scene.find_children("*", "LevelIntro", true, false):
		intro.close()
	_lineup(manager.current_scene, WINNING[0])
	var diamonds := SaveData.diamonds()
	var again := await _fight(manager)
	if again[0] != 2 or again[1] or SaveData.diamonds() != diamonds:
		_fail("[smoke-tutorial] 再通关不再给钻石，实际 %s" % [again])
	await _press_ending(manager, "LevelSelect")
	await _check_replay_once(manager)
	manager.current_scene._on_back_button_pressed()
	await _frames(2)


## 结束时的内容只算一次：回放不再调 ending、不再弹获得皮肤的提示（第一次弹过的关掉了），钻石照第一次的写；
## 回放的中途从菜单退出也回到开战前的页面
func _check_replay_once(manager: Node) -> void:
	var calls := []
	manager._on_start_battle({"lineups": {1: [["soldier", ""]], 2: [["erlang", ""]]}, "ending": func(winner: int) -> Dictionary:
		calls.append(winner)
		return {"diamonds": 1, "skins": ["phoenix.ink"], "buttons": [{"text": "ui.level_setup.level_select", "style": "primary", "on_press": func(): pass}]}})
	await _frames(2)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	battle_manager._on_skip_button_pressed()
	await _frames(3)
	var gains := manager.get_node("main").find_children("*", "SkinGain", true, false)
	if gains.size() != 1:
		_fail("[smoke-replay] 第一次结束应弹获得皮肤的提示")
	for gain in gains:
		gain.close()
	await _frames(2)
	await _replay_twice(manager, "[smoke-replay] 带皮肤和钻石的")
	if calls != [2]:
		_fail("[smoke-replay] 结束时放什么只在第一次结束时问，实际问了 %d 次" % calls.size())
	var page: Node = manager.current_scene
	manager.get_node("main").find_child("Replay", true, false).pressed.emit()
	await _frames(3)
	var menu: GameMenu = manager.get_node("main").open_menu()
	menu.back_pressed.emit()
	menu.close()
	await _frames(3)
	if manager.has_node("main") or manager.current_scene != page or not page.visible:
		_fail("[smoke-replay] 回放的中途退出应回到开战前的页面")


## 开场的框：进关时弹一个，标题是"第 N 关 · 关卡名"，文字是这一关的（不是 key），说明的条数和这一关列的一样；"开始"关掉
func _check_intro(setup: Node, id: String, label: String) -> void:
	var intros := setup.find_children("*", "LevelIntro", true, false)
	if intros.size() != 1:
		_fail("[smoke-tutorial] %s进关应弹一个开场的框，实际 %d 个" % [label, intros.size()])
		return
	var text: RichTextLabel = intros[0].find_child("Text", true, false)
	var glossary: Node = intros[0].find_child("Glossary", true, false)
	var rows: int = glossary.get_child_count() - 1 if glossary else 0
	if text.text == "" or text.text.begins_with("level_intro.") or rows != LevelDB.terms(id).size():
		_fail("[smoke-tutorial] %s开场的框：文字 %s，说明 %d 条（应是 %d 条）" % [label, text.text.left(20), rows, LevelDB.terms(id).size()])
	intros[0].find_child("Start", true, false).pressed.emit()
	await _frames(1)
	if Modal.top(runner) != null:
		_fail("[smoke-tutorial] %s点“开始”应关掉开场的框" % label)


## 按顺序摆上阵容（[角色, 装备]，先摆角色再把装备拖上去）
func _lineup(setup: Node, lineup: Array) -> void:
	var slots: Array = setup.get_node("player_card_slots").get_children()
	for i in lineup.size():
		for id in lineup[i]:
			if id:
				_place(setup, _hand_card(setup, id), slots[i])


## 场上的卡都拖回手牌（放在最后，拆开）
func _clear_lineup(setup: Node) -> void:
	for slot in setup.get_node("player_card_slots").get_children():
		if slot.card_in_slot:
			_place(setup, slot.card_in_slot, null)


## 开始战斗 → 跳过 → 等结束，停在结果上：[胜负, 结果那里的钻石（"+1"，没有是 ""）, 获得皮肤的提示（没有是 null）]
func _fight(manager: Node) -> Array:
	manager.current_scene._on_start_battle_pressed()
	await _frames(2)
	var battle: Node = manager.get_node("main")
	var battle_manager: Node = battle.get_node("battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	battle_manager._on_skip_button_pressed()
	while battle_manager.winner == 0:
		await runner.process_frame
	_check_replay(battle_manager, "smoke-tutorial")
	var gains := battle.find_children("*", "SkinGain", true, false)
	return [battle_manager.winner, battle._diamonds.get_node("Amount").text if battle._diamonds.visible else "", gains[0] if gains else null]


## 战斗结束时的按钮（开战的一方给的），按先后
func _ending_buttons(manager: Node) -> Array:
	return manager.get_node("main")._buttons.get_children().filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return String(b.name))


## 点战斗结束时的一个按钮（name），等回到开战前的页面（或按钮换的页面）
func _press_ending(manager: Node, name: String) -> void:
	manager.get_node("main")._buttons.get_node(name).pressed.emit()
	await _frames(3)


## 布阵交互规则（docs/design/ui.md 5.1），用示例关卡的手牌：
## 秃鹫、食人花、半精灵人、虎人、战旗、尖刺拳套
func _check_lineup_rules(manager: Node) -> void:
	var setup: Node = manager.current_scene
	var s: Array = setup.get_node("player_card_slots").get_children()
	setup._on_start_battle_pressed()
	await _frames(1)
	if manager.has_node("main"):
		failures.append("[smoke-lineup] 一个角色都没上场也开始了战斗")
	for dialog in setup.find_children("*", "Dialog", true, false):
		dialog._close(true)
	await _frames(1)
	# 拖动：移动超过点一下的距离才打开拖动层；能放的卡位写着动作名；右键、Esc 取消，放回手牌
	var cards: Node = setup.get_node("advanced_card_manager")
	var dragged := _hand_card(setup, "vulture")
	cards.start_drag(dragged)
	if cards.layer != null:
		failures.append("[smoke-drag] 还没移动就打开了拖动层")
	_listen()
	cards.drag_to(s[0].global_position)
	var deploy_all := {"hand": "ui.drop.hand"}
	for i in s.size():
		deploy_all[i] = "ui.drop.deploy"
	_expect_zones(cards, s, deploy_all, "闯关：拖手牌的角色，队列空着")
	if cards.layer.hot.get("target") != s[0] or dragged.modulate.a >= 1:
		failures.append("[smoke-drag] 指针所在的卡位应发光，原卡留下半透明的影子")
	cards.cancel_drag()
	_expect_heard(["pickup"], "拖起来又取消")
	await _frames(1)
	_listen()
	_drag(cards, dragged, dragged.global_position + Vector2(0, 30))
	_expect_heard(["pickup", "drop"], "手牌拿起来又放回原来的位置")
	await _frames(1)
	_listen()
	_drag(cards, dragged, s[0].global_position)
	_expect_heard(["pickup", "drop"], "拖到卡位上")
	cards._leave_slot(dragged)
	cards._to_hand(dragged, 0)
	await _frames(1)
	if cards.layer != null or dragged not in setup.get_node("player_hand").player_hand or dragged.modulate != Color.WHITE:
		failures.append("[smoke-drag] 取消拖动后应关掉拖动层，卡回到手牌")
	cards.start_drag(dragged)
	cards.drag_to(s[2].global_position)
	manager.back()
	await _frames(1)
	if cards.card_being_dragged != null or dragged not in setup.get_node("player_hand").player_hand or Modal.top(runner) != null:
		failures.append("[smoke-drag] 拖动中 Esc 应先取消拖动，不打开菜单")
	cards.start_drag(_hand_card(setup, "war_banner"))
	cards.drag_to(s[0].global_position)
	_expect_zones(cards, s, {"hand": "ui.drop.hand"}, "闯关：拖装备，队列空着（空卡位不亮）")
	cards.cancel_drag()
	# 每一步：拖哪张（手牌的 id 或卡位的序号）、松在哪（卡位的序号，或 blank 空白处、enemy 对方那一排、
	# hand_at_1 手牌第 1、2 张之间）、之后的队列（前几个卡位）和手牌（带装备的写"角色+装备"）
	var steps := [
		["war_banner", 0, [[]], ["vulture", "maneater", "half_elf", "tiger_man", "war_banner", "spiked_gauntlet"], "装备不能单独上场：弹回原处"],
		["vulture", 0, [["vulture", ""]], ["maneater", "half_elf", "tiger_man", "war_banner", "spiked_gauntlet"], "角色放入空格"],
		["maneater", 1, [["vulture", ""], ["maneater", ""]], ["half_elf", "tiger_man", "war_banner", "spiked_gauntlet"], "角色放入空格"],
		["war_banner", 0, [["vulture", "war_banner"], ["maneater", ""]], ["half_elf", "tiger_man", "spiked_gauntlet"], "装备拖到角色上：合并"],
		["spiked_gauntlet", 0, [["vulture", "spiked_gauntlet"], ["maneater", ""]], ["half_elf", "tiger_man", "war_banner"],
			"装备拖到已合并的卡上：换装备，旧装备放到拖上去的那张原来的位置"],
		[1, 0, [["maneater", ""], ["vulture", "spiked_gauntlet"]], ["half_elf", "tiger_man", "war_banner"], "场上互换"],
		["half_elf", 0, [["half_elf", ""], ["vulture", "spiked_gauntlet"]], ["maneater", "tiger_man", "war_banner"],
			"手牌占位：换下来的放到拖上去的那张原来的位置"],
		[1, "blank", [["half_elf", ""], ["vulture", "spiked_gauntlet"]], ["maneater", "tiger_man", "war_banner"], "松在空白处：弹回原处"],
		[1, "enemy", [["half_elf", ""], ["vulture", "spiked_gauntlet"]], ["maneater", "tiger_man", "war_banner"], "松在对方那一排：弹回原处"],
		[1, "hand_at_1", [["half_elf", ""], []], ["maneater", "vulture", "spiked_gauntlet", "tiger_man", "war_banner"],
			"拖回手牌：按松手的位置排进去，拆开，装备紧跟在后面"],
		[0, 0, [["half_elf", ""], []], ["maneater", "vulture", "spiked_gauntlet", "tiger_man", "war_banner"], "拖回原来的格子：不变"],
	]
	var hand: Node = setup.get_node("player_hand")
	for step in steps:
		var card = s[step[0]].card_in_slot if step[0] is int else _hand_card(setup, step[0])
		var at: Vector2
		match step[1]:
			"blank":
				at = Vector2(setup.size.x - 20, setup.size.y / 2)
			"enemy":
				at = cards.enemy_cards[2].global_position
			"hand_at_1":
				at = Vector2((hand.player_hand[0].starting_position.x + hand.player_hand[1].starting_position.x) / 2, hand.row_rect().get_center().y)
			_:
				at = s[step[1]].global_position
		_drag(cards, card, at)
		await _frames(1)
		var got := []
		for i in step[2].size():
			var c = s[i].card_in_slot
			got.append([c.card_id, c.equip_id] if c else [])
		if got != step[2] or _hand_ids(setup) != step[3]:
			failures.append("[smoke-lineup] %s：期望 %s、手牌 %s，实际 %s、手牌 %s" % [step[4], step[2], step[3], got, _hand_ids(setup)])
	# 区域和动作名：第 1 位半精灵人。手牌的角色：有人"替换"、空的"上场"；装备：只有有人的"装备"；场上的卡：别的卡位"移到这里"、"互换"，原来的卡位不亮
	var labels := {"hand": "ui.drop.hand", 0: "ui.drop.replace"}
	for i in range(1, s.size()):
		labels[i] = "ui.drop.deploy"
	cards.start_drag(_hand_card(setup, "maneater"))
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, labels, "闯关：拖手牌的角色")
	cards.cancel_drag()
	cards.start_drag(_hand_card(setup, "spiked_gauntlet"))
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, {"hand": "ui.drop.hand", 0: "ui.drop.equip"}, "闯关：拖手牌的装备")
	cards.cancel_drag()
	_place(setup, _hand_card(setup, "maneater"), s[3])
	labels = {"hand": "ui.drop.hand", 3: "ui.drop.swap"}
	for i in range(1, s.size()):
		if i != 3:
			labels[i] = "ui.drop.move"
	cards.start_drag(s[0].card_in_slot)
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, labels, "闯关：拖场上的卡")
	cards.drag_to(cards.player_hand_reference.row_rect().get_center())
	cards.finish_drag()
	await _frames(1)
	if s[0].card_in_slot != null or _hand_card(setup, "half_elf") == null:
		failures.append("[smoke-lineup] 场上的卡拖到手牌那一排应回手")
	_place(setup, s[3].card_in_slot, null)
	_place(setup, _hand_card(setup, "half_elf"), s[0])
	# 整理手牌：按图鉴的默认顺序（卡牌序号）
	hand.sort_hand()
	var numbers: Array = hand.player_hand.map(func(c): return CardDB.card(c.card_id if c.card_id else c.equip_id).no)
	var sorted := numbers.duplicate()
	sorted.sort()
	if numbers != sorted:
		failures.append("[smoke-lineup] 整理手牌后应按序号排列，实际 %s" % [numbers])


## 手牌的先后（接着 _check_lineup_rules：第 1 位半精灵人，其余空着；结束时还是这样）：手牌里拖到第一张前面是换顺序；
## 场上带装备的角色拖到手牌两张中间，排进去、拆开，装备紧跟在后面；手牌占位换下来的带装备的角色整张放到拖上去的那张原来的位置；
## 手牌里带装备的角色松在空白处弹回原处、拆开；手牌那一排往下到屏幕边
func _check_hand_order(setup: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-hand-order] " + text)
	var cards: Node = setup.get_node("advanced_card_manager")
	var hand: Node = setup.get_node("player_hand")
	var s: Array = setup.get_node("player_card_slots").get_children()
	var row: Rect2 = hand.row_rect()
	if not is_equal_approx(cards.hand_zone.end.y, setup.size.y) or cards.hand_zone.position.y > row.position.y:
		fail.call("手牌区应往下一直到屏幕边，实际 %s（屏幕高 %d）" % [cards.hand_zone, setup.size.y])
	var y: float = row.get_center().y
	hand.sort_hand()
	await _frames(1)
	var ids := _hand_ids(setup)
	_drag(cards, hand.player_hand[-1], Vector2(hand.player_hand[0].starting_position.x - 20, y))
	await _frames(1)
	var expect := [ids[-1]] + ids.slice(0, -1)
	if _hand_ids(setup) != expect:
		fail.call("拖到第一张前面应换到最前面：期望 %s，实际 %s" % [expect, _hand_ids(setup)])
	# 场上带装备的角色拖到手牌第 1、2 张中间
	_place(setup, _hand_card(setup, "war_banner"), s[0])
	ids = _hand_ids(setup)
	_drag(cards, s[0].card_in_slot, Vector2((hand.player_hand[0].starting_position.x + hand.player_hand[1].starting_position.x) / 2, y))
	await _frames(1)
	expect = ids.slice(0, 1) + ["half_elf", "war_banner"] + ids.slice(1)
	if s[0].card_in_slot != null or _hand_ids(setup) != expect:
		fail.call("场上带装备的角色拖到手牌中间应排进去、拆开：期望 %s，实际 %s" % [expect, _hand_ids(setup)])
	# 手牌占位：带装备的半精灵人整张放到虎人原来的位置；再松在空白处：弹回原处、拆开
	_place(setup, _hand_card(setup, "half_elf"), s[0])
	_place(setup, _hand_card(setup, "war_banner"), s[0])
	ids = _hand_ids(setup)
	var k := ids.find("tiger_man")
	_place(setup, _hand_card(setup, "tiger_man"), s[0])
	await _frames(1)
	expect = ids.duplicate()
	expect[k] = "half_elf+war_banner"
	if _hand_ids(setup) != expect:
		fail.call("换下来的带装备的角色应整张放到虎人原来的位置：期望 %s，实际 %s" % [expect, _hand_ids(setup)])
	_drag(cards, hand.player_hand[k], Vector2(setup.size.x - 20, setup.size.y / 2))
	await _frames(1)
	expect = ids.duplicate()
	expect[k] = "half_elf"
	expect.insert(k + 1, "war_banner")
	if _hand_ids(setup) != expect:
		fail.call("手牌里带装备的角色松在空白处应弹回原处、拆开：期望 %s，实际 %s" % [expect, _hand_ids(setup)])
	_place(setup, _hand_card(setup, "half_elf"), s[0])
	if s[0].card_in_slot.card_id != "half_elf" or s.slice(1).any(func(slot): return slot.card_in_slot != null):
		fail.call("结束时应是第 1 位半精灵人，其余空着")
	await _frames(1)


## 插入（接着 _check_hand_order：第 1 位半精灵人，其余空着；结束时还是这样）：缝在哪；没停够就松手，在缝上弹回原处、
## 在卡牌的边缘按那张牌算（替换）；停够了旁边的牌滑开、往后让一格，让出来的那一格也算插入，松手插进去；场上的牌往它原来的格让；
## 滑开之后移出去牌滑回去；在卡牌上停多久都是替换、互换；装备没有缝；"下场时拆开装备"关着时，场上带装备的角色拖到手牌、
## 细看的"回手牌"都整张回手牌（手牌那一排写"放回手牌"）
func _check_insert(setup: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-insert] " + text)
	var cards: Node = setup.get_node("advanced_card_manager")
	var hand: Node = setup.get_node("player_hand")
	var s: Array = setup.get_node("player_card_slots").get_children()
	var lineup := func() -> Array: return s.slice(0, 4).map(func(slot): return _card_name(slot.card_in_slot) if slot.card_in_slot else "")
	var expect := func(want: Array, label: String) -> void:
		if lineup.call() != want:
			fail.call("%s：期望 %s，实际 %s" % [label, want, lineup.call()])
	_place(setup, _hand_card(setup, "maneater"), s[1])
	_place(setup, _hand_card(setup, "vulture"), s[2])
	var tiger := _hand_card(setup, "tiger_man")
	cards.start_drag(tiger)
	cards.drag_to(_gap_at(cards, s, 1))
	if _gaps(cards) != [0, 1, 2]:
		fail.call("手牌的角色能插的缝应是第 1、2、3 张的左边，实际 %s" % [_gaps(cards)])
	if cards.layer.hot.get("style") != "gap":
		fail.call("指针在缝上应点亮这条缝")
	cards.finish_drag()
	await _frames(1)
	expect.call(["half_elf", "maneater", "vulture", ""], "没停够松在缝上：弹回原处")
	if tiger not in hand.player_hand:
		fail.call("没停够松在缝上：牌回到手牌")
	_drag(cards, tiger, _gap_at(cards, s, 1, true))
	await _frames(1)
	expect.call(["half_elf", "tiger_man", "vulture", ""], "没停够松在卡牌的边缘：按那张牌算（替换）")
	cards.start_drag(_hand_card(setup, "maneater"))
	await _dwell(cards, _gap_at(cards, s, 1))
	if cards.layer.opened.is_empty() or s[1].card_in_slot.destination() != s[2].position or s[2].card_in_slot.destination() != s[3].position:
		fail.call("停够了旁边的牌应滑开、往后让一格")
	cards.drag_to(s[1].global_position)
	if cards.layer.opened.is_empty() or not is_same(cards.layer.hot, cards.layer.opened):
		fail.call("滑开之后让出来的那一格也算插入")
	cards.finish_drag()
	await _frames(1)
	expect.call(["half_elf", "maneater", "tiger_man", "vulture"], "滑开之后松手：插进去")
	cards.start_drag(s[0].card_in_slot)
	await _dwell(cards, _gap_at(cards, s, 3))
	cards.finish_drag()
	await _frames(1)
	expect.call(["maneater", "tiger_man", "half_elf", "vulture"], "场上的牌往右插：中间的牌往它原来的格让")
	cards.start_drag(s[3].card_in_slot)
	await _dwell(cards, _gap_at(cards, s, 1))
	var opened: bool = not cards.layer.opened.is_empty()
	cards.drag_to(Vector2(setup.size.x - 20, setup.size.y / 2))
	if not opened or not cards.layer.opened.is_empty() or s[1].card_in_slot.destination() != s[1].position:
		fail.call("滑开之后移出去：牌应滑回去")
	cards.finish_drag()
	await _frames(1)
	expect.call(["maneater", "tiger_man", "half_elf", "vulture"], "滑开之后移到空白处松手：弹回原处")
	cards.start_drag(s[3].card_in_slot)
	await _dwell(cards, s[1].global_position)
	cards.finish_drag()
	await _frames(1)
	expect.call(["maneater", "vulture", "half_elf", "tiger_man"], "在卡牌上停多久都是互换")
	cards.start_drag(_hand_card(setup, "war_banner"))
	cards.drag_to(s[1].global_position)
	if _gaps(cards) != []:
		fail.call("装备没有能插的缝，实际 %s" % [_gaps(cards)])
	cards.cancel_drag()
	# 下场时不拆装备：拖到手牌、细看的"回手牌"都整张回手牌
	GameSettings.split_equip = false
	_place(setup, _hand_card(setup, "war_banner"), s[0])
	cards.start_drag(s[0].card_in_slot)
	cards.drag_to(hand.row_rect().get_center())
	if _lit_zones(cards, s).get("hand") != "ui.drop.hand":
		fail.call("不拆装备时拖场上带装备的角色，手牌那一排应写“放回手牌”")
	cards.finish_drag()
	await _frames(1)
	if s[0].card_in_slot != null or not "maneater+war_banner" in _hand_ids(setup):
		fail.call("不拆装备时拖到手牌应整张回手牌，实际手牌 %s" % [_hand_ids(setup)])
	_place(setup, _hand_card(setup, "maneater"), s[0])
	cards.to_hand(s[0].card_in_slot)
	await _frames(1)
	if _hand_ids(setup)[-1] != "maneater+war_banner":
		fail.call("不拆装备时细看的“回手牌”应整张放在手牌最后，实际 %s" % [_hand_ids(setup)])
	GameSettings.split_equip = true
	cards.split(_hand_card(setup, "maneater"))
	for slot in s:
		if slot.card_in_slot:
			cards.to_hand(slot.card_in_slot)
	_place(setup, _hand_card(setup, "half_elf"), s[0])
	await _frames(1)
	if s[0].card_in_slot.card_id != "half_elf" or s.slice(1).any(func(slot): return slot.card_in_slot != null) or "maneater+war_banner" in _hand_ids(setup):
		fail.call("结束时应是第 1 位半精灵人，其余空着、手牌都拆开")


## 闯关布阵的细看面板（接着 _check_hand_order：第 1 位半精灵人，其余空着）：
## 手牌的角色"上场"到第一个空卡位，带装备的多一个"拆开"（装备紧跟在后面）；场上的卡"回手牌"，带装备的多一个"卸下装备"
## （装备放在手牌最后，角色留在场上）；对方的卡没有按钮；没有空位时"上场"灰掉
func _check_setup_detail(setup: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-setup-detail] " + text)
	var cards: Node = setup.get_node("advanced_card_manager")
	var s: Array = setup.get_node("player_card_slots").get_children()
	# 点一下：按下又松开、没动
	var tap := func(card: Node) -> CardDetail:
		if cards.can_pick(card):
			cards.start_drag(card)
			cards.finish_drag()
		else:
			cards.tap_card(card)
		var open := setup.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
		return open[0] if open.size() == 1 else null
	var buttons := func(detail: CardDetail) -> Dictionary:
		var found := {}
		for button in detail.find_children("*", "UiButton", true, false):
			found[button.text] = button
		return found
	var detail: CardDetail = tap.call(_hand_card(setup, "vulture"))
	if detail == null:
		fail.call("点手牌应打开细看面板")
		return
	var found: Dictionary = buttons.call(detail)
	if found.keys() != ["ui.level_setup.deploy"] or found["ui.level_setup.deploy"].disabled:
		fail.call("手牌的角色应只有可以按的“上场”，实际 %s" % [found.keys()])
		detail.close()
		return
	found["ui.level_setup.deploy"].pressed.emit()
	await _frames(1)
	if s[1].card_in_slot == null or s[1].card_in_slot.card_id != "vulture":
		fail.call("“上场”应放到第一个空卡位（第 2 位）")
		return
	detail = tap.call(s[1].card_in_slot)
	found = buttons.call(detail)
	if found.keys() != ["ui.level_setup.to_hand"]:
		fail.call("场上的卡应只有“回手牌”，实际 %s" % [found.keys()])
	else:
		found["ui.level_setup.to_hand"].pressed.emit()
		await _frames(1)
		if s[1].card_in_slot != null or _hand_card(setup, "vulture") == null:
			fail.call("“回手牌”后第 2 位应空着、秃鹫回到手牌")
	# 带装备的角色（场上的、手牌里的）拖起来，手牌那一排写"拆开放回手牌"（松在那里会拆开）
	var hand_label := func(card: Node) -> String:
		cards.start_drag(card)
		cards.drag_to(s[2].global_position)
		var label: String = _lit_zones(cards, s).get("hand", "")
		cards.cancel_drag()
		return label
	# 带装备的手牌：半精灵人装上战旗，再被秃鹫占位，整张回手
	_place(setup, _hand_card(setup, "war_banner"), s[0])
	if hand_label.call(s[0].card_in_slot) != "ui.drop.split_hand":
		fail.call("拖场上带装备的角色，手牌那一排应写“拆开放回手牌”")
	detail = tap.call(s[0].card_in_slot)
	found = buttons.call(detail)
	if found.keys() != ["ui.level_setup.to_hand", "ui.sandbox.unequip"]:
		fail.call("场上带装备的角色应有“回手牌”“卸下装备”，实际 %s" % [found.keys()])
		detail.close()
	else:
		found["ui.sandbox.unequip"].pressed.emit()
		await _frames(1)
		if s[0].card_in_slot == null or s[0].card_in_slot.equip_id != "" or _hand_ids(setup)[-1] != "war_banner":
			fail.call("“卸下装备”后角色应留在场上、战旗放在手牌最后，实际手牌 %s" % [_hand_ids(setup)])
		_place(setup, _hand_card(setup, "war_banner"), s[0])
	_place(setup, _hand_card(setup, "vulture"), s[0])
	await _frames(1)
	var combined: Node = null
	for card in setup.get_node("player_hand").player_hand:
		if card.card_id == "half_elf" and card.equip_id == "war_banner":
			combined = card
	if combined == null:
		fail.call("被占位的带装备的卡应整张回手")
		return
	if combined.behind == null or combined.behind.position != Vector2(combined.BEHIND, -combined.BEHIND):
		fail.call("手牌里带装备的角色后面应叠着装备牌、往右上错开")
	if hand_label.call(combined) != "ui.drop.split_hand":
		fail.call("拖手牌里带装备的角色，手牌那一排应写“拆开放回手牌”")
	await _frames(1)
	detail = tap.call(combined)
	found = buttons.call(detail)
	if found.keys() != ["ui.level_setup.deploy", "ui.level_setup.split"]:
		fail.call("带装备的手牌应有“上场”“拆开”，实际 %s" % [found.keys()])
		detail.close()
	else:
		var k: int = setup.get_node("player_hand").player_hand.find(combined)
		found["ui.level_setup.split"].pressed.emit()
		await _frames(1)
		if _hand_ids(setup).slice(k, k + 2) != ["half_elf", "war_banner"]:
			fail.call("“拆开”后半精灵人应留在原处、战旗紧跟在后面，实际 %s" % [_hand_ids(setup)])
	# 对方的卡：没有按钮，不会进手牌
	var enemy: Node = cards.enemy_cards[0]
	detail = tap.call(enemy)
	if detail == null or not buttons.call(detail).is_empty() or enemy in setup.get_node("player_hand").player_hand:
		fail.call("对方的卡应打开没有按钮的面板，也不进手牌")
	if detail:
		detail.close()
	# 双击：手牌的角色上场到第一个空卡位（第 2 位）；装备、场上的卡双击没有作用（面板开着）；第二下来得太晚不算
	detail = tap.call(_hand_card(setup, "maneater"))
	_second_tap(detail)
	await _frames(1)
	if s[1].card_in_slot == null or s[1].card_in_slot.card_id != "maneater" or is_instance_valid(detail) and not detail.is_queued_for_deletion():
		fail.call("双击手牌的角色应关掉面板、上场到第 2 位")
	for card in [_hand_card(setup, "war_banner"), s[1].card_in_slot]:
		detail = tap.call(card)
		_second_tap(detail)
		if detail.is_queued_for_deletion() or s[1].card_in_slot.card_id != "maneater":
			fail.call("双击装备、场上的卡应没有作用")
		detail.close()
		await _frames(1)
	detail = tap.call(_hand_card(setup, "half_elf"))
	detail._double_until = Time.get_ticks_msec() - 1
	_second_tap(detail)
	if detail.is_queued_for_deletion() or s[2].card_in_slot != null:
		fail.call("第二下超过 %s 秒不算双击" % CardDetail.DOUBLE_TAP)
	detail.close()
	await _frames(1)
	# 没有空位：卡位都占满（这一关 7 个卡位，手牌的角色不够，先多发几张），"上场"灰掉
	for id in ["toad", "fairy", "wisp", "soldier"]:
		cards.add_card_to_hand_by_id(id)
	for slot in s:
		if slot.card_in_slot == null:
			var spare: Array = setup.get_node("player_hand").player_hand.filter(func(c): return c.card_id != "" and c.equip_id == "")
			if spare.is_empty():
				break
			cards.place_card(spare[0], slot)
	var left: Array = setup.get_node("player_hand").player_hand.filter(func(c): return c.card_id != "")
	if s.all(func(slot): return slot.card_in_slot != null) and not left.is_empty():
		detail = tap.call(left[0])
		if not buttons.call(detail)["ui.level_setup.deploy"].disabled:
			fail.call("没有空位时“上场”应灰掉")
		_second_tap(detail)
		if not left[0].has_meta("shake") or left[0] not in setup.get_node("player_hand").player_hand:
			fail.call("没有空位时双击，牌应抖一下、留在手牌")
	else:
		fail.call("没能把卡位占满")
	await _frames(1)


## 手牌的排法：8 张、12 张。都在这一排里、贴着底、不超过牌少时的大小；8 张只整排缩小（不小于 0.8 倍）；
## 12 张叠压：不小于 0.68 倍，每张露出的不少于七成、也不少于卡名的右端。场上的卡没有叠在后面的装备牌
func _check_hand(setup: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-hand] " + text)
	var hand: Node = setup.get_node("player_hand")
	var cards: Node = setup.get_node("advanced_card_manager")
	var extra := ["toad", "fairy", "wisp", "soldier", "paladin", "porcupine", "holy_water", "necklace", "iron_sword", "holy_shield", "tiger", "angel"]
	for count in [8, 12]:
		while hand.player_hand.size() > count:
			var card = hand.player_hand.back()
			hand.remove_card_from_hand(card)
			card.free()
		while hand.player_hand.size() < count:
			cards.add_card_to_hand_by_id(extra.pop_front())
		var plan: Dictionary = hand.arrangement()
		var s0: float = hand.card_scale
		var width: float = CardFace.WIDTH * plan.scale
		var row: Rect2 = hand.row_rect().grow_individual(0, -12, 0, -12)
		for card in hand.player_hand:
			var rect := Rect2(card.starting_position - card.face.get_size() / 2, card.face.get_size())
			if rect.position.x < row.position.x - 0.5 or rect.end.x > row.end.x + 0.5 or absf(rect.end.y - row.end.y) > 0.5:
				fail.call("%d 张：牌应在这一排里、贴着底，实际 %s，这一排 %s" % [count, rect, row])
				break
		if plan.scale > s0 + 0.001:
			fail.call("%d 张：不应比牌少时大" % count)
		if count == 8 and plan.scale < 0.8 * s0 - 0.001:
			fail.call("8 张应只整排缩小（不小于 0.8 倍），实际 %.2f 倍" % (plan.scale / s0))
		if count == 12:
			var longest: float = hand.player_hand.map(func(c): return CardFace.name_width(c.card_id if c.card_id else c.equip_id)).max()
			var need: float = maxf(0.7 * width, (CardFace.WIDTH / 2 + longest / 2) * plan.scale)
			if plan.scale < 0.68 * s0 - 0.001 or plan.step < need - 0.5:
				fail.call("12 张：不小于 0.68 倍、每张露出 %d 以上，实际 %.2f 倍、露出 %d" % [need, plan.scale / s0, plan.step])
	if cards.get_parent().get_node("player_card_slots").get_children().any(func(slot): return slot.card_in_slot and slot.card_in_slot.behind):
		fail.call("场上的卡不应叠着装备牌")


## 悬停一律是指针下最上面那张（12 张叠压的手牌）：两张重叠的地方是上面那张，只露出下面那张的地方是下面那张，移开是没有
func _check_hover(setup: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-hover] " + text)
	var board: BoardDrag = setup.get_node("advanced_card_manager")
	var cards: Array = setup.get_node("player_hand").player_hand
	for card in cards:
		card.stop_moving()
		card.position = card.starting_position
	await runner.physics_frame
	var lower = cards[4]
	var upper = cards[5]
	var half: Vector2 = upper.face.get_size() / 2
	var at := {"重叠的地方": [Vector2(upper.position.x - half.x + 4, upper.position.y), upper],
		"只露出下面那张的地方": [Vector2(lower.position.x - half.x + 4, lower.position.y), lower], "牌外": [Vector2(4, 4), null]}
	for where in at:
		# 无头运行时窗口和画布的大小不同：按屏幕变换换算成 Input 的坐标
		var motion := InputEventMouseMotion.new()
		motion.position = board.get_viewport().get_screen_transform() * board.get_canvas_transform() * at[where][0]
		motion.global_position = motion.position
		Input.parse_input_event(motion)
		await runner.physics_frame
		board._update_hover()
		if board.hovered != at[where][1]:
			fail.call("指针在%s应悬停 %s，实际 %s（指针 %s）" % [where, at[where][1].card_id if at[where][1] else "没有",
				board.hovered.card_id if board.hovered else "没有", board.get_global_mouse_position()])


## 模拟玩家把卡拖到某个格子（null 表示空白处：右列下面，不在任何区域里）：按下、移过去、松开
## 拖一张卡到卡位上；slot 是 null 时放回手牌那一排的最右边（放在最后，带装备的拆开）
func _place(setup: Node, card: Node, slot: Node) -> void:
	var row: Rect2 = setup.get_node("player_hand").row_rect()
	_drag(setup.get_node("advanced_card_manager"), card, slot.global_position if slot else Vector2(row.end.x - 4, row.get_center().y))


## 手牌从左到右：卡的 id，带装备的角色写"角色+装备"
func _hand_ids(setup: Node) -> Array:
	return setup.get_node("player_hand").player_hand.map(_card_name)


func _card_name(card: Node) -> String:
	if card.card_id and card.equip_id:
		return "%s+%s" % [card.card_id, card.equip_id]
	return card.card_id if card.card_id else card.equip_id


func _hand_card(setup: Node, id: String) -> Node:
	for card in setup.get_node("player_hand").player_hand:
		if (card.card_id if card.card_id else card.equip_id) == id:
			return card
	return null


## 单人模式的选择框里点闯关，进关卡选择（真的按下、松开，走 TilePanel 的点击）
func _open_levels(manager: Node) -> void:
	_click_tile(_solo_box(manager).find_child("Levels", true, false))
	await _frames(2)


## 关卡选择的已通关样式和存档一致（选中的标签页里的关卡）
func _check_cleared_tiles(select: Node, label: String) -> void:
	var ids: Array = LevelDB.in_group(select._group)
	var tiles := select.find_children("*", "LevelTile", true, false)
	for i in tiles.size():
		if tiles[i].cleared != SaveData.is_cleared(ids[i]):
			failures.append("[smoke-records] %s：关卡 %s 的已通关样式和存档不一致" % [label, ids[i]])
