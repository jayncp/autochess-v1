extends "res://tests/page_harness.gd"
## 截图（capture.gd 调用）：冒险模式的一局（adv_*，和样稿 mockups/adventure/ 的同名图对应）：备战页面、选对手、卡包、选天赋、
## 战斗之后、加成的标签、对着目标用的效果牌、结算页；单人模式的选择框（solo_*）。手机另有安全区（adv_safe_*）。
## mockup_run 摆成样稿的那一局，特殊事件、调试工具的截图也用它。

## 样稿的两个对手（第 6 回合）：这一回合的卡包是 2★ 包，强敌赢了另给 4 金币
const FOES := [
	{"code": "tiger+wooden_sword / soldier+lionheart / pixie / sludge+halo / butterfly", "rating": -5.5, "kind": "built", "tier": "weak", "pack": "star_2", "gold": 0, "view": "all"},
	{"code": "minotaur+iron_sword / shield_guard+holy_shield / half_elf / fairy+halo / dryad / tiger_man", "rating": -3.7, "kind": "meta", "tier": "strong", "pack": "star_2", "gold": 4, "view": "all"},
]
## 最后一个回合的首领（样稿的强敌的阵容，没有卡包和金币）
const BOSS := {"code": "minotaur+iron_sword / shield_guard+holy_shield / half_elf / fairy+halo / dryad / tiger_man", "rating": 5.9, "kind": "meta",
	"tier": "boss", "pack": "", "gold": 0, "view": "all"}


## 收起商店后细栏下面的对方一排（adv_foe_*，和样稿 mockups/foe/ 对应）：没选、没选时一个顺序未知一个前一半、精英、选了、
## 选了前一半、装备未知、顺序未知（7 个人）、有东西没选完时"选对手"灰着、拖牌；设置里选"更大的牌"（adv_foe_off）；
## 设置里选"完整对手"（adv_full_*，和样稿 mockups/foe/full_* 对应）：选了、7 个人、没选、精英、前一半，另有没选和选了顺序未知的、拖牌、按住 Tab
func foe_strip(manager: Node) -> void:
	const LONG := "minotaur+iron_sword / shield_guard+holy_shield / half_elf+butterfly_wings / fairy+halo / dryad+venom_sac / tiger_man+war_horn / naga+thorns"
	var run := await mockup_run(manager)
	var page: Control = manager.current_scene
	page.set_collapsed(true)
	var show := func(name: String, foes: Array, picked: int) -> void:
		run.foes = foes
		run.picked = picked
		page.refresh()
		await _frames(4)
		await runner.shot("adv_foe_" + name)
	var strong: Dictionary = FOES[1].merged({"code": LONG}, true)
	var half: Dictionary = strong.merged({"view": "half"}, true)
	var equip: Dictionary = strong.merged({"view": "equip"}, true)
	var order: Dictionary = strong.merged({"view": "order", "order": [3, 0, 4, 1, 5, 2, 6]}, true)
	await show.call("none", [FOES[0], strong], -1)
	if global_var.touch:
		await runner.safe_shot(page, "adv_foe_safe")
	await show.call("none_order", [FOES[0].merged({"view": "half"}, true), order], -1)
	await show.call("none_elite", [FOES[1].merged({"tier": "elite", "pack": "", "gold": 10, "elite": "elite"}, true)], -1)
	await show.call("chosen", [FOES[0], strong], 1)
	await show.call("chosen_half", [FOES[0], half], 1)
	await show.call("chosen_equip", [FOES[0], equip], 1)
	await show.call("chosen_order", [FOES[0], order], 1)
	page.board.start_drag(page.board.hand_node.player_hand[0])
	page.board.drag_to(page.board.slots[4].position)
	await _frames(4)
	await runner.shot("adv_foe_drag")
	page.board.cancel_drag()
	GameSettings.collapsed_view = "cards"
	page._layout()
	await show.call("off", [FOES[0], strong], 1)
	GameSettings.collapsed_view = "full"
	page.set_collapsed(true)
	var full := func(name: String, foes: Array, picked: int) -> void:
		run.foes = foes
		run.picked = picked
		page.refresh()
		await _frames(4)
		await runner.shot("adv_full_" + name)
	await full.call("chosen", FOES.duplicate(true), 1)
	if global_var.touch:
		await runner.safe_shot(page, "adv_full_safe")
	await full.call("long", [FOES[0], strong], 1)
	page.board.start_drag(page.board.hand_node.player_hand[0])
	page.board.drag_to(page.board.slots[4].position)
	await _frames(4)
	await runner.shot("adv_full_drag")
	page.board.cancel_drag()
	if not global_var.touch:
		var tab := InputEventKey.new()
		tab.keycode = KEY_TAB
		tab.pressed = true
		page._input(tab)
		await _frames(4)
		await runner.shot("adv_full_keys")
		tab.pressed = false
		page._input(tab)
	await full.call("none", FOES.duplicate(true), -1)
	await full.call("none_elite", [FOES[1].merged({"tier": "elite", "pack": "", "gold": 10, "elite": "elite"}, true)], -1)
	await full.call("half", [FOES[0], half], 1)
	await full.call("none_order", [FOES[0], order], -1)
	await full.call("order", [FOES[0], order], 1)
	GameSettings.collapsed_view = "foe"


## 冒险模式的一局：备战页面（没选对手、选了强敌、手牌里的卡包、点一下、拖到场上、概况、收起、菜单），选对手（两个、7 个都带装备、查看），
## 最后一个回合的首领（对手那一行、选对手的一层、选了之后），
## 打开卡包（三帧、摆好、只开出两张、细看），选天赋的弹窗（6 张、删了露出、删空、只剩 1 张、收起后的备战页面、选对手只能看、
## 选中飞到一半、落到牌子上），战斗之后（战斗中、赢、输、重来的次数用完了、只剩 1 点生命、
## 确认、平、最后一个回合、确认），结算页（出局、止步、通关、从对局记录接出来的 adv_result_from），对着目标用的效果牌（adv_item_*：拖到场上、拖到手牌里的目标上
## 停够之后 adv_item_drag_hand（手牌叠压时 adv_item_drag_hand_stacked）、装备复制器对角色身上的装备 adv_item_drag_equip、adv_item_pick_equip，
## 手牌叠压时点选目标 adv_item_pick_stacked），入口（主菜单、继续还是新的一局、放弃的确认）；手机另有安全区
func run(manager: Node) -> void:
	var run := await mockup_run(manager)
	var page: Control = manager.current_scene
	var board: BuildBoard = page.board
	await runner.shot("adv_build_default")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_build")
	page.open_status()
	await _frames(4)
	await runner.shot("adv_build_status")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_status")
	Modal.top(runner).free()
	if not global_var.touch:
		# PC 悬停在牌子上的天赋：右边的小牌子
		var motion := InputEventMouseMotion.new()
		motion.position = page.plaque._seats[0][0].get_center()
		page.plaque._gui_input(motion)
		await _frames(3)
		await runner.shot("adv_build_tip_pc")
		page.plaque._hover_talent("")
	page.set_collapsed(true)
	await _frames(4)
	await runner.shot("adv_build_collapsed")
	# 设置里选"更大的牌"：没有对方一排
	GameSettings.collapsed_view = "cards"
	page._layout()
	await _frames(4)
	await runner.shot("adv_build_collapsed_cards")
	GameSettings.collapsed_view = "foe"
	page._layout()
	# 免费刷新剩 2 次：刷新按钮右上角的小圆（收起后的细栏里、展开的经济区里）
	run.player.free_refreshes = 2
	page.refresh()
	await _frames(3)
	await runner.shot("adv_build_free_collapsed")
	page.set_collapsed(false)
	await _frames(3)
	await runner.shot("adv_build_free")
	run.player.free_refreshes = 0
	# 利息的两种变化（样稿 interest）：翻倍（每枚叠着两枚）、上限 6（排两行）、两个都有；收起后的细栏里同样
	var gold := run.player.gold
	for name in ["double", "cap6", "both"]:
		var mods: Array = {"double": [["interest", "mul", 2]], "cap6": [["interest_cap", "add", 3]],
			"both": [["interest", "mul", 2], ["interest_cap", "add", 3]]}[name]
		run.player.modifiers = mods.map(func(m): return {"stat": m[0], "op": m[1], "value": m[2], "talent": "capture"})
		run.player.gold = 21 if name == "double" else 43
		page.refresh()
		await _frames(3)
		await runner.shot("adv_interest_" + name)
		if name == "both":
			page.set_collapsed(true)
			await _frames(3)
			await runner.shot("adv_interest_both_collapsed")
			page.set_collapsed(false)
	run.player.modifiers = []
	run.player.gold = gold
	page.refresh()
	var menu: GameMenu = page.open_menu()
	await _frames(3)
	await runner.shot("adv_build_menu")
	menu.free()
	# 选对手
	var layer: PickLayer = page.open_pick()
	await _frames(4)
	await runner.shot("adv_pick_default")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_pick")
	layer.free()
	run.foes[1].code = "minotaur+iron_sword / shield_guard+holy_shield / half_elf+butterfly_wings / fairy+halo / dryad+venom_sac / tiger_man+war_horn / naga+thorns"
	layer = page.open_pick()
	await _frames(4)
	await runner.shot("adv_pick_long")
	layer.free()
	# 对手的信息遮住了（中等、困难）：弱的只看得到前一半、强的装备未知；弱的顺序未知；选了之后对手那一行的头像
	run.foes[0]["view"] = "half"
	run.foes[1]["view"] = "equip"
	layer = page.open_pick()
	await _frames(4)
	await runner.shot("adv_pick_masked")
	layer.free()
	run.foes[0].merge({"view": "order", "order": [3, 0, 4, 1, 2]}, true)
	layer = page.open_pick()
	await _frames(4)
	await runner.shot("adv_pick_order")
	layer.free()
	run.pick_opponent(1)
	page.refresh()
	await _frames(4)
	await runner.shot("adv_build_chosen_masked")
	run.foes = FOES.duplicate(true)
	run.pick_opponent(1)
	page.refresh()
	await _frames(4)
	await runner.shot("adv_build_chosen")
	layer = page.open_view()
	await _frames(4)
	await runner.shot("adv_pick_view")
	layer.free()
	# 最后一个回合的首领：对手那一行、牌子（还没选）、选对手的一层、选了之后
	run.player.turn = run.rounds()
	run.foes = [BOSS.duplicate(true)]
	run.picked = -1
	page.refresh()
	await _frames(4)
	await runner.shot("adv_build_boss")
	layer = page.open_pick()
	await _frames(4)
	await runner.shot("adv_pick_boss")
	layer.free()
	run.pick_opponent(0)
	page.refresh()
	await _frames(4)
	await runner.shot("adv_build_boss_chosen")
	# 手牌里的卡包：留着、点一下（细看面板里是"打开"）、拖出手牌那一排（整屏的"松开就打开"）
	run = await mockup_run(manager, ["beast_low"])
	page = manager.current_scene
	board = page.board
	run.pick_opponent(1)
	page.refresh()
	await _frames(4)
	await runner.shot("adv_build_pack")
	var pack = board.hand_node.player_hand.filter(func(c): return c.card_id == "beast_low")[0]
	var pack_detail := board.open_detail(pack)
	await runner.create_timer(CardDetail.open_time() + 0.05).timeout
	await runner.shot("adv_build_pack_detail")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_pack_detail")
	pack_detail.free()
	board.start_drag(pack)
	board.drag_to(board.slots[4].global_position)
	await _frames(4)
	await runner.shot("adv_build_pack_drag")
	board.cancel_drag()
	await _frames(3)
	# 打开卡包：样稿的三帧（落下、一晃、一闪），再加飞出的中途、落定的一刻，播完摆好（和落定的一刻对比，牌不能有位移）；
	# 手里有两张老虎（卡包里的老虎"已有 2 + 觉醒"）。摆出来的牌换成样稿的三张：直接换卡牌节点的卡面（换了状态再重摆会打断动画）
	run.player.gain("tiger")
	page.refresh()
	run.player.pool.take("tiger")
	await runner.create_timer(0.5).timeout
	pack = board.hand_node.player_hand.filter(func(c): return c.card_id == "beast_low")[0]
	page.use_item(pack)
	var fx: PackFx = page.find_children("*", "PackFx", true, false)[0]
	fx._tween.pause()
	var shown := ["tiger", "porcupine", "alpha_wolf"]
	for c in run.player.card_offer().cards:
		run.player.pool.put(c)
	run.player.card_offer().cards = shown.duplicate()
	for i in shown.size():
		run.player.pool.take(shown[i])
		var node = board.pending_cards[i]
		load_card.show_cards(node, shown[i], "")
		node.pending_id = shown[i]
		node.near = shown[i] == "tiger"
		node.face.glow = shown[i] == "tiger"
	var at := 0.0
	for frame in [[0.15, "1"], [0.47, "2"], [0.72, "3"], [0.85, "fly"], [PackFx.FALL + PackFx.SHAKE + PackFx.FLY + 0.001, "land"]]:
		fx._tween.custom_step(frame[0] - at)
		at = frame[0]
		await _frames(2)
		await runner.shot("adv_pack_open_" + frame[1])
	fx._tween.play()
	await runner.create_timer(PackFx.END * 2 + 0.15).timeout
	page.refresh()
	await _frames(4)
	await runner.shot("adv_pack_three")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_pack")
	var detail := board.open_detail(board.pending_cards[0])
	detail.set_form(true)
	await runner.create_timer(CardDetail.open_time() + 0.05).timeout
	await runner.shot("adv_pack_detail")
	detail.free()
	run.player.card_offer().cards = ["tiger", "porcupine"]
	run.player.pool.put("alpha_wolf")
	page.refresh()
	await _frames(4)
	await runner.shot("adv_pack_two")
	# 天赋给的"几张里选 1 张"一次拿 2 张
	run.player.pending_cards[-1] = {"kind": "pick", "source": "t085", "cards": ["tiger", "porcupine", "alpha_wolf"], "gain": 2}
	run.player.pool.take("alpha_wolf")
	page.refresh()
	await _frames(4)
	await runner.shot("adv_pick_gain")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_pick_gain")
	# 选天赋的弹窗：6 张、删了第 1 张（烧到一半、露出下面那张刚翻开发白光）、再删就空了、一共只剩 1 张；收起后的备战页面、
	# 选对手那一层只能看；再打开选中，飞到牌子上的座（飞到一半）；天赋卡和图标一览
	run.player.pending_cards.clear()
	run.picked = -1
	run.player.talent_order = [2, 2, 2]
	run.player.offer_talents(2)
	page.refresh()
	page.flow.open_talent()
	await _frames(4)
	await runner.shot("adv_talent_six")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_talent")
	page.apply(run.player.discard_talent(0))
	await runner.create_timer(TalentLayer.BURN * 0.45).timeout
	await runner.shot("adv_talent_burn")
	await runner.create_timer(TalentLayer.RISE_DELAY + TalentLayer.RISE + 2 * TalentLayer.FLIP - TalentLayer.BURN * 0.45 + 0.02).timeout
	await runner.shot("adv_talent_revealed")
	await runner.create_timer(TalentLayer.SHINE + 0.2).timeout
	page.apply(run.player.discard_talent(0))
	await runner.create_timer(TalentLayer.BURN + 0.1).timeout
	await runner.shot("adv_talent_empty")
	for i in [1, 1, 2]:
		if run.player.can_discard_talent(i) == "":
			page.apply(run.player.discard_talent(i))
	await runner.create_timer(TalentLayer.BURN + 0.1).timeout
	await runner.shot("adv_talent_last")
	page.flow.talent_layer.fold_button.pressed.emit()
	await _frames(4)
	await runner.shot("adv_talent_folded")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_talent_folded")
	var waiting: PickLayer = page.open_pick()
	await _frames(4)
	await runner.shot("adv_pick_wait")
	waiting.free()
	var talents: TalentLayer = page.flow.open_talent()
	await _frames(4)
	page.flow._choose_talent(talents.slots.find_custom(func(slot): return slot.has("card")))
	talents._tween.pause()
	talents._tween.custom_step(TalentLayer.CHOSEN * 0.55)
	await _frames(2)
	await runner.shot("adv_talent_chosen")
	talents._tween.custom_step(TalentLayer.CHOSEN)
	await _frames(4)
	await runner.shot("adv_talent_landed")
	var sheet := _talent_sheet()
	runner.view.add_child(sheet)
	await _frames(4)
	await runner.shot("adv_talent_cards")
	sheet.free()
	# 战斗之后
	await _adventure_battle(manager, "fight", [["tiger_man", "war_banner"], ["soldier", ""], ["soldier", ""], ["fairy", ""]], 1)
	await _adventure_battle(manager, "win", [["erlang", ""], ["erlang", ""]], 1)
	await _adventure_battle(manager, "loss", [["soldier", ""], ["pixie", ""]], 1)
	await _adventure_battle(manager, "loss_hint", [["soldier", ""], ["pixie", ""]], 1)
	await _adventure_battle(manager, "loss_weak", [["soldier", ""], ["pixie", ""]], 0)
	await _adventure_battle(manager, "spent", [["soldier", ""], ["pixie", ""]], 1)
	await _adventure_battle(manager, "last", [["soldier", ""]], 1)
	await _adventure_battle(manager, "draw", [["soldier", ""]], 1, "soldier")
	await _adventure_battle(manager, "final", [["soldier", ""]], 0)
	await _bonus_shots(manager)
	await _target_item_shots(manager)
	await _skin_shots(manager)
	# 结算页
	for end in ["out", "stop", "clear"]:
		run = await mockup_run(manager)
		run.end = end
		run.results = ["win", "win", "win", "loss", "win", "win", "loss", "win", "draw", "win", "loss", "win", "loss", "loss"]
		run.player.turn = 14
		run.player.life = 0
		run.diamonds = {"progress": 4, "strong": 3, "clear": 0}
		if end != "out":
			run.results = range(20).map(func(i): return "loss" if i in [3, 10] else ("draw" if i == 8 else "win"))
			run.results[19] = "win" if end == "clear" else "loss"
			run.player.turn = 20
			run.player.life = 3
			run.diamonds = {"progress": 6, "strong": 7, "clear": 3 if end == "clear" else 0}
		manager._show_summary(run)
		await _frames(6)
		await runner.shot("adv_result_" + end)
		if global_var.touch and end == "out":
			await runner.safe_shot(manager.current_scene, "adv_safe_result_out")
	# 从对局记录接出来的一局（adv_result_from）：钻石那一条换成"接自对局记录，不计奖励"
	run.from = {"file": "20261210-2135-abandon.json.gz", "turn": 5}
	manager._show_summary(run)
	await _frames(6)
	await runner.shot("adv_result_from")
	run.from = {}
	# 第一次通关简单：结算页上先弹获得皮肤的提示
	SaveData.add_skins(["phoenix.ink"])
	manager._show_summary(run, ["phoenix.ink"])
	await _frames(6)
	await runner.shot("adv_skin_gain")
	if global_var.touch:
		await runner.safe_shot(manager.current_scene, "adv_safe_skin_gain")
	AdventureRun.current = null
	RunSave.clear()
	manager.load_menu_scene()
	await _frames(4)
	await runner.shot("adv_entry_menu")


## 单人模式的选择框：没有正在进行的一局、选难度、能继续（和放弃的确认）、不能继续
func solo(manager: Node) -> void:
	manager.get_node("MenuScene")._on_single_mode_pressed()
	await _frames(5)
	await runner.shot("solo_none")
	# 选难度：简单通关过两次、中等打过一局（解锁了），困难锁着
	SaveData.note_run_start("easy", 1)
	SaveData.note_turn("easy", 20)
	for i in 4:
		SaveData.note_run_start("easy", 1)
	SaveData.note_clear("easy")
	SaveData.note_clear("easy")
	SaveData.note_run_start("medium", 1)
	SaveData.note_turn("medium", 13)
	manager.find_child("Start", true, false).pressed.emit()
	await _frames(5)
	await runner.shot("solo_difficulty")
	if global_var.touch:
		await runner.safe_shot(manager.get_node("MenuScene"), "solo_difficulty_safe")
	manager.load_menu_scene()
	await _frames(2)
	var run := AdventureRun.new(RunConfig.for_adventure(6, "easy"))
	run.persist = true
	run.begin()
	run.player.life = 4
	run.player.turn = 6
	TalentEngine.take(run.player, "t001", 1)
	for unit in [["tiger_man", "war_banner"], ["soldier", ""], ["soldier", ""], ["fairy", ""]]:
		var k := run.player.first_empty_slot()
		run.player.gain(unit[0])
		run.player.drop([RunState.HAND, run.player.hand.size() - 1], [RunState.LINEUP, k])
		if unit[1]:
			run.player.gain(unit[1])
			run.player.drop([RunState.HAND, run.player.hand.size() - 1], [RunState.LINEUP, k])
	run._save()
	manager.get_node("MenuScene")._on_single_mode_pressed()
	await _frames(5)
	await runner.shot("solo_continue")
	if global_var.touch:
		await runner.safe_shot(manager.get_node("MenuScene"), "solo_safe")
	manager.find_child("NewRun", true, false).pressed.emit()
	await _frames(5)
	await runner.shot("solo_confirm")
	# 确认框挂在选择框里面：一起去掉（直接 free 外面那层之后里面的已经没了，会崩）
	for dialog in manager.find_children("*", "Modal", true, false):
		dialog.queue_free()
	await _frames(2)
	# 存着的一局不能继续（来自旧版本）
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RunSave.path))
	saved.run.player.version = RunState.VERSION - 1
	FileAccess.open(RunSave.path, FileAccess.WRITE).store_string(JSON.stringify(saved))
	manager.get_node("MenuScene")._on_single_mode_pressed()
	await _frames(5)
	await runner.shot("solo_cannot")
	for dialog in manager.find_children("*", "Modal", true, false):
		dialog.queue_free()
	await _frames(2)
	RunSave.clear()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 摆成样稿的那一局（第 6 回合、生命 4/5、3 级 14 经验、21 金币，前五回合赢赢赢输赢；样稿的队列、手牌、两个对手），打开备战页面。
## items 是手牌末尾加的效果牌；lineup 给了就换掉队列
func mockup_run(manager: Node, items: Array = [], lineup: Array = []) -> AdventureRun:
	RunSave.clear()
	var run := AdventureRun.start(6, "easy", false)
	var state := run.player
	run.results = ["win", "win", "win", "loss", "win"]
	# 第 3 回合选了"获得 10 金币"（样稿的零花钱，银色），金币下面再改
	TalentEngine.take(state, "t001", 1)
	state.turn = 6
	state.life = 4
	state.level = 3
	state.xp = 14
	state.gold = 21
	state.pending_talents.clear()
	state.pending_cards.clear()
	for id in ["tiger", "holy_water", "porcupine", "wooden_sword", "shield_guard"] + items:
		state.gain(id)
	for unit in lineup if lineup else [["tiger_man", "war_banner"], ["soldier", ""], ["soldier", ""], ["fairy", ""]]:
		var k := state.first_empty_slot()
		state.gain(unit[0])
		state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, k])
		if unit[1]:
			state.gain(unit[1])
			state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, k])
	# 商店同样稿
	_stock_shop(state, ["soldier", "half_elf", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"])
	run.foes = FOES.duplicate(true)
	manager._open_adventure()
	await _frames(8)
	return run


## 拖手牌第 item 张效果牌到手牌第 k 张上，停够（发光、上方写"对 X 使用 Y"）；指针在露出来的那一部分的右下（PC 上跟手的小卡在指针处，
## 不挡住左上的装备那一小块）
func _dwell_on_hand(board: BuildBoard, item: int, k: int) -> void:
	board.start_drag(board.card_at([RunState.HAND, item]))
	var rect := board._target_rect([RunState.HAND, k], false)
	board.drag_to(rect.position + rect.size * Vector2(0.7, 0.75))
	await runner.create_timer(BoardDrag.INSERT_DELAY + 0.1).timeout
	await _frames(4)


## 换了皮肤之后（docs/design/ui.md 6.6）：商店、手牌、场上和战斗里的牌，对手的同名卡，都是用着的皮肤（老虎、士兵、小精灵-娘化，
## 二郎真君-国风墨韵）；截完换回原版
func _skin_shots(manager: Node) -> void:
	var used := ["tiger.girl", "soldier.girl", "pixie.girl", "erlang.ink"]
	SaveData.add_skins(used)
	for id in used:
		SkinDB.use(SkinDB.skin(id).card, id)
	var run := await mockup_run(manager, [], [["erlang", ""], ["soldier", ""], ["pixie", ""], ["tiger", "war_banner"]])
	var page: Control = manager.current_scene
	await runner.shot("adv_build_skins")
	run.foes[0].code = "tiger / soldier / mimic / pixie"
	run.pick_opponent(0)
	page.refresh()
	page._on_start_pressed()
	await _frames(4)
	manager.get_node("main/battle_manager")._on_start_battle_pressed_battle()
	await runner.create_timer(1.8).timeout
	await runner.shot("adv_battle_skins")
	for id in used:
		SkinDB.use(SkinDB.skin(id).card, "")
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 天赋卡和图标一览（样稿 talent_cards）：三种品质的正面（每种品质的第一条天赋）、背面；13 个类别的图标（品质轮着），概况和牌子上的大小
func _talent_sheet() -> Control:
	var sheet := ColorRect.new()
	sheet.color = Color(0.05, 0.06, 0.16)
	sheet.size = runner.view.size
	sheet.z_index = 3000
	var card_size := Vector2(TalentCard.ASPECT, 1) * 300
	var left := (sheet.size.x - 6 * card_size.x - 5 * 40) / 2
	for quality in [1, 2, 3]:
		var id: String = TalentDB.all().keys().filter(func(t): return int(TalentDB.talent(t).quality) == quality)[0]
		for card in [TalentCard.make(id), TalentCard.back(quality)]:
			card.size = card_size
			card.position = Vector2(left + (2 * (quality - 1) + (0 if card.talent else 1)) * (card_size.x + 40), 120)
			sheet.add_child(card)
	var gap := sheet.size.x / (TalentDB.CATEGORIES.size() + 1)
	for i in TalentDB.CATEGORIES.size():
		var category: String = TalentDB.CATEGORIES[i]
		var quality := i % 3 + 1
		var texture: Texture2D = load("res://assets/ui/talents/%s_%d.png" % [category, quality])
		var center := Vector2(gap * (i + 1), 700)
		sheet.draw.connect(func():
			for at in [[center, 72.0], [center + Vector2(0, 80), 33.0]]:
				var s: float = at[1] * TalentBadge.ART_SCALE
				sheet.draw_texture_rect(texture, Rect2(at[0] - Vector2.ONE * s / 2, Vector2.ONE * s), false)
			UiDraw.centered(sheet, UiStyle.SANS_MEDIUM, tr("talent_category." + category), center + Vector2(0, 130), 18,
				Color(1, 0.94, 0.84, 0.85)))
	return sheet


## 战斗之后的一张：kind 是 fight（战斗中）、win、loss（强敌：卡包划掉）、loss_weak（弱的：卡包照给）、
## loss_hint（有次数的难度，两种重来上面写还能重打几次）、spent（有次数的难度，这一回合重来的次数用完了）、last（只剩 1 点生命）、draw、final（最后一个回合的首领：两种重来、再战、结束这一局）；
## last、final 另截点了"结束这一局"的确认。我方是 lineup，对手是样稿的第 foe 个（draw 换成 foe_code）
func _adventure_battle(manager: Node, kind: String, lineup: Array, foe: int, foe_code := "") -> void:
	var run := await mockup_run(manager, [], lineup)
	var page: Control = manager.current_scene
	if kind == "last":
		run.player.life = 1
	if kind == "loss_hint":
		run.config.adventure.retries = 3
		run.retries_used = 1
	if kind == "spent":
		run.config.adventure.retries = 3
		run.retries_used = 3
	if kind == "final":
		run.player.turn = run.rounds()
		run.results = range(19).map(func(i): return "win")
		run.foes = [BOSS.duplicate(true)]
	if foe_code:
		run.foes[foe].code = foe_code
	run.pick_opponent(foe)
	page.refresh()
	page._on_start_pressed()
	await _frames(4)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	if kind == "fight":
		await runner.create_timer(2.5).timeout
		await runner.shot("adv_result_fight")
		if global_var.touch:
			await runner.safe_shot(manager.get_node("main"), "adv_safe_result_fight")
	else:
		await _frames(2)
		battle_manager._on_skip_button_pressed()
		await _frames(6)
		await runner.shot("adv_result_" + kind)
		if global_var.touch and kind in ["loss", "final"]:
			await runner.safe_shot(manager.get_node("main"), "adv_safe_result" + ("_final" if kind == "final" else ""))
		if kind in ["last", "final"]:
			manager.get_node("main")._buttons.find_child("End", false, false).pressed.emit()
			await _frames(5)
			await runner.shot("adv_result_%s_confirm" % kind)
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 加成的标签（docs/design/art-direction.md 3.3）：全队的加成（上场的角色战斗力各 +5、3 名以上动物时狂暴 +2）和牌上的标签
## （每回合永久 +1，3 次）：备战页面上紫色的数；细看面板的"加成"：虎人带着空心（基础技能-1 清空，狂暴 +2 没生效），
## 牛头人带着千机之匣（倍数）；战斗开始时；5 名神族时圣骑士附加的庇护（点开"附加"的说明）
func _bonus_shots(manager: Node) -> void:
	var run := await mockup_run(manager, [], [["tiger_man", "hollow"], ["tiger", ""], ["minotaur", "clockwork_box"], ["fairy", ""]])
	var page: Control = manager.current_scene
	var state := run.player
	for id in ["t139", "t148", "t151"]:
		TalentEngine.take(state, id, 2)
	state.lineup_slots[0].tags = [{"kind": "strength", "amount": 1, "source": "t146", "count": 3}]
	page.refresh()
	await _frames(4)
	await runner.shot("adv_bonus_build")
	for shot in [[0, "adv_bonus_detail"], [2, "adv_bonus_detail_times"]]:
		page.board.open_detail(page.board.card_at([RunState.LINEUP, shot[0]]))
		await runner.create_timer(CardDetail.open_time() + 0.05).timeout
		await runner.shot(shot[1])
		for detail in page.find_children("*", "CardDetail", true, false):
			detail.free()
	run.pick_opponent(0)
	page.refresh()
	page._on_start_pressed()
	await _frames(6)
	await runner.shot("adv_bonus_battle")
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)
	# 5 名神族时各附加 1 层庇护：圣骑士的细看面板，点附加的那一行展开"附加"的说明
	run = await mockup_run(manager, [], [["paladin", ""], ["angel", ""], ["fairy", ""], ["holy_elf", ""]])
	page = manager.current_scene
	state = run.player
	state.level = 5
	state.gain("elf_priestess")
	state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, state.first_empty_slot()])
	TalentEngine.take(state, "t151", 2)
	page.refresh()
	await _frames(4)
	page.board.open_detail(page.board.card_at([RunState.LINEUP, 0]))
	await runner.create_timer(CardDetail.open_time() + 0.05).timeout
	for button in page.find_children("Attach", "Button", true, false):
		button.pressed.emit()
	await _frames(3)
	await runner.shot("adv_bonus_detail_attach")
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.free()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 对着目标用的效果牌（docs/design/ui.md 6.9）：拖蛋白粉到场上的目标（能用的卡位亮、写"使用"，上方"对 士兵 使用 蛋白粉"；
## 手牌里的目标金色虚线、不写字）、
## 拖高级复制器到手牌里的豪猪上停够之后（豪猪发光，上方"对 豪猪 使用 高级复制器"；手牌叠压时同样）、
## 拖装备复制器到手牌里带金色蛇首的小精灵上停够之后（框在装备那一小块；场上虎人的军旗同样，写"复制"）和它的点选、点选目标的状态
## （高级复制器：场上和手牌里能用的都亮，上面一行提示）、用了之后（蛋白粉打上的标签飘一个数）、置换摆出来的几张、
## 带着成长装备的角色的细看面板、技能书点选目标（没有基础技能的不亮）和它的细看面板（使用、卖出 +0）、效果牌和成长装备的卡面一览
func _target_item_shots(manager: Node) -> void:
	var run := await mockup_run(manager, ["protein", "copier_high", "swap"])
	var page: Control = manager.current_scene
	var board = page.board
	var state := run.player
	var at := func(id: String) -> Node: return board.card_at([RunState.HAND, state.hand.map(func(i): return i.card).find(id)])
	var protein = at.call("protein")
	board.start_drag(protein)
	board.drag_to(board.slots[1].position)
	await _frames(4)
	await runner.shot("adv_item_drag")
	board.finish_drag()
	await runner.create_timer(0.35).timeout
	await runner.shot("adv_item_used")
	page.use_item(at.call("copier_high"))
	board.picker.point(board.slots[0].position)
	await _frames(4)
	await runner.shot("adv_item_pick")
	board.end_pick()
	page.use_target(at.call("swap"), [RunState.LINEUP, 2])
	await _frames(6)
	await runner.shot("adv_item_swap")
	page.choose_pending(0)
	# 成长装备 II 装在虎人身上，已经长了 5 回合（虎人身上一条战斗力 +6 ×5，来源是这件装备）：细看面板
	state.gain("growth_gear_2")
	state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, 0])
	var grow: int = CardDB.card("growth_gear_2").special_skills[CardDB.GROW].amount
	state.lineup_slots[0].tags = [{"kind": "strength", "amount": grow, "source": "growth_gear_2", "count": 5}]
	page.refresh()
	await _frames(4)
	board.open_detail(board.card_at([RunState.LINEUP, 0]))
	await runner.create_timer(CardDetail.open_time() + 0.05).timeout
	await runner.shot("adv_item_growth")
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.free()
	# 技能书只能对有基础技能的角色用：场上圣骑士、带狮心的豪猪不亮，虎人、精灵亮；技能书的细看面板（使用、卖出 +0）
	run = await mockup_run(manager, ["skill_book"], [["paladin", ""], ["porcupine", "lionheart"], ["tiger_man", "war_banner"], ["fairy", ""]])
	page = manager.current_scene
	state = run.player
	var book = page.board.card_at([RunState.HAND, state.hand.size() - 1])
	page.use_item(book)
	page.board.picker.point(page.board.slots[0].position)
	await _frames(4)
	await runner.shot("adv_item_pick_book")
	page.board.end_pick()
	page.board.open_detail(book)
	await runner.create_timer(CardDetail.open_time() + 0.05).timeout
	await runner.shot("adv_item_detail")
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.free()
	# 手牌叠压时点选目标（adv_item_pick_stacked）：每张牌的框只画露出来的那一部分，指针在第 2 张上
	run = await mockup_run(manager, ["angel", "pixie", "wisp", "toad", "fairy", "butterfly", "sludge", "copier_high"])
	page = manager.current_scene
	state = run.player
	page.use_item(page.board.card_at([RunState.HAND, state.hand.size() - 1]))
	page.board.picker.point(page.board.card_at([RunState.HAND, 1]).position)
	await _frames(4)
	await runner.shot("adv_item_pick_stacked")
	page.board.end_pick()
	# 手牌叠压时拖到手牌里的目标上停够之后（adv_item_drag_hand_stacked）：只画露出来的那一部分，天使发光
	await _dwell_on_hand(page.board, state.hand.size() - 1, 5)
	await runner.shot("adv_item_drag_hand_stacked")
	page.board.cancel_drag()
	# 拖高级复制器到手牌里的豪猪上停够之后（adv_item_drag_hand）
	run = await mockup_run(manager, ["copier_high"])
	page = manager.current_scene
	state = run.player
	await _dwell_on_hand(page.board, state.hand.size() - 1, 2)
	await runner.shot("adv_item_drag_hand")
	page.board.cancel_drag()
	# 装备复制器：手牌里带金色蛇首的小精灵（从场上拿下来、不拆开），场上虎人带着军旗；拖到小精灵上停够之后、点选
	run = await mockup_run(manager, ["equip_copier"], [["tiger_man", "war_banner"], ["soldier", ""], ["pixie", "golden_serpent_head"], ["fairy", ""]])
	page = manager.current_scene
	state = run.player
	state.drop([RunState.LINEUP, 2], [RunState.HAND, 0], false)
	page.refresh()
	await _frames(4)
	await _dwell_on_hand(page.board, state.hand.size() - 1, 0)
	await runner.shot("adv_item_drag_equip")
	page.board.cancel_drag()
	page.use_item(page.board.card_at([RunState.HAND, state.hand.size() - 1]))
	page.board.picker.point(page.board.slots[0].position)
	await _frames(4)
	await runner.shot("adv_item_pick_equip")
	page.board.end_pick()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)
