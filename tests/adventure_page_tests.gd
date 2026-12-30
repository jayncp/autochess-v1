extends "res://tests/page_harness.gd"
## 冒险模式一局的界面的冒烟检查，由 smoke_tests.gd 的冒烟流程调用：
## 新的一局 → 收起商店后的对方一排（两种设置、没选和选了、精英、遮挡）→ 点对手那一行选对手 → 开战 → 赢了拿到卡包 → 双击打开（动画落定没有跳变）、没选完时选对手只能看、再开一包盖在上面、
## 选一张 → 效果牌的拖动（挪位置、整屏的"用"、不能用时弹回）→ 输了调整阵容（回到开战前）→ 重来这回合（回到选定那一刻）
## → 输了继续（生命少 1）→ 选天赋的弹窗（自动打开、收起、选对手只能看、再打开、保存并退出再继续又自动打开、删一张、点空白处收起、
## 买一张牌、再打开选一张）、天赋给的拿 2 张 → 拖出手牌那一排用一张快速升级 → 事件的弹窗（自动打开、收起、主按钮和指南针、
## 选对手只能看、复制选目标、魔鬼交易确认、放弃确认、精英的对手那一行和选对手那一层、指定下一个事件）→ 额外的天赋（牌子上的"+N"、
## 飞过来、悬停、概况里的"额外"一行和来源）→ 保存并退出 → 继续（和退出前一样）
## → 出局到结算页 → 再来一局、打到通关到结算页。
## 每一步查页面上的数和状态一致、该灰的按钮是灰的。用正式的回合表（easy）；对手直接换成数得清的（士兵、三个二郎神），
## 结果因此是定的。存档用测试专用的文件。

## 开局的种子：点"开始"、"再来一局"开的一局由它定（商店、天赋、事件、卡包每次一样，不看运气）
const SEED := 1
## 弱的打得过（士兵），强的打不过（三个二郎神）
const WEAK := {"code": "soldier", "rating": -1.0, "kind": "built", "tier": "weak", "pack": "beast_low", "gold": 0, "view": "all"}
const STRONG := {"code": "erlang / erlang / erlang", "rating": 3.0, "kind": "meta", "tier": "strong", "pack": "beast_low", "gold": 4, "view": "all"}

var manager: Node
var page: Control
var run: AdventureRun
var state: RunState:
	get:
		return run.player


func _init(test_runner) -> void:
	super(test_runner, "[smoke-adventure] ")


func run_all(manager_: Node) -> void:
	manager = manager_
	RunSave.path = TestFiles.path("adventure_run.json")
	RunSave.clear()
	await _check_difficulty_select()
	var box: SoloSelect = _solo_box(manager)
	if box == null or box.find_child("Start", true, false) == null or box.find_child("Continue", true, false) != null \
			or not tr("ui.solo.no_run") in box.find_children("Note", "Label", true, false).map(func(l): return l.text):
		_fail("没有存着的一局时，单人模式的选择框里冒险应写“没有正在进行的对局”，只有金色的“开始”")
		return
	seed(SEED)
	box.find_child("Start", true, false).pressed.emit()
	await _frames(1)
	if manager.find_children("*", "DifficultySelect", true, false).size() != 1 or not is_instance_valid(box) or box.is_queued_for_deletion():
		_fail("点“开始”应在单人模式的选择框上面打开选难度的一层")
	await _choose_difficulty(manager)
	page = manager.current_scene
	run = AdventureRun.current
	if run == null or not page.has_method("apply") or run.player.turn != 1:
		_fail("点“开始”应开始第 1 回合")
		return
	await _check_masked()
	await _check_foe_strip()
	await _check_win()
	await _check_pack()
	await _check_item_drag()
	await _check_retry_and_continue()
	await _check_talent()
	await _check_talent_shown()
	await _check_level_item()
	await _check_event()
	await _check_event_pick()
	await _check_extras()
	await _check_save_quit()
	await _check_out()
	await _check_clear()
	await _check_skin_gain()
	RunSave.clear()


## 获得皮肤的提示：结算页上弹出这张皮肤（SkinTile），"去图鉴看看"进图鉴的皮肤分区、打开这张皮肤的细看
func _check_skin_gain() -> void:
	var finished := AdventureRun.start(SEED, "easy", false)
	finished.end = "clear"
	manager._show_summary(finished, ["phoenix.ink"])
	await _frames(2)
	var gains: Array = manager.current_scene.find_children("*", "SkinGain", true, false)
	var tiles: Array = gains[0].find_children("*", "SkinTile", true, false) if gains else []
	if tiles.size() != 1 or tiles[0].skin_id != "phoenix.ink":
		_fail("获得皮肤的提示应有九天玄凤-国风墨韵这一张")
		return
	gains[0].find_child("ToBook", true, false).pressed.emit()
	await _frames(2)
	var book: Node = manager.current_scene
	var details: Array = book.find_children("*", "CardDetail", true, false) if book else []
	if book == null or book.get("tab") != "skins" or details.size() != 1 or details[0].shown_skin() != "phoenix.ink":
		_fail("去图鉴看看：应进图鉴的皮肤分区、打开九天玄凤的细看停在这张皮肤上")
	for detail in details:
		detail.free()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(2)


## 选难度的一层：三块按先后，各写每回合重打几次；中等、困难锁着（暗着、写怎么解锁、点了不选）；简单通关过一次中等就能选，开发模式下都能选；
## 战绩（通关几次 / 开了几局、最远的回合）没打过不写；点一块是选它、这一层关掉
func _check_difficulty_select() -> void:
	var saved := FileAccess.get_file_as_string(SaveData.path) if FileAccess.file_exists(SaveData.path) else ""
	TestFiles.write(SaveData.path, JSON.stringify({"version": SaveData.VERSION, "levels": {}, "adventure": {"easy": {"played": 3, "cleared": 0, "best": 12}}}))
	SaveData.load()
	var dev := GameSettings.dev_mode
	GameSettings.dev_mode = false
	var tiles := func(box: DifficultySelect) -> Array:
		return ["Easy", "Medium", "Hard"].map(func(n): return box.find_child(n, true, false))
	var box := DifficultySelect.open(manager)
	await _frames(2)
	var found: Array = tiles.call(box)
	var open_ := found.map(func(t): return t != null and t.clickable)
	var locks := found.map(func(t): return t != null and t.find_child("Lock", true, false) != null)
	var hearts := found.map(func(t): return t.find_child("Hearts", true, false).get_child_count() if t else 0)
	var stats: Array = found.map(func(t): return t.find_child("Stats", true, false).get_child_count() if t and t.clickable else -1)
	if open_ != [true, false, false] or locks != [false, true, true] or hearts != [5, 4, 3] or stats[0] != 2:
		_fail("选难度：只有简单能选、中等和困难锁着，心 5、4、3，简单写战绩：%s %s %s %s" % [open_, locks, hearts, stats])
	if found[2] and found[2].find_child("Views", true, false).get_child_count() != 4:
		_fail("困难的对手信息：“每个对手随机一种”和三种看法各一行")
	var retries := found.map(func(t): return t.find_child("Retries", true, false).text if t else "")
	if retries != [tr("ui.difficulty.retries_any")] + [4, 3].map(func(n): return tr("ui.difficulty.retries") % n):
		_fail("每档写“每回合重打 N 次”（简单不限、4、3）：%s" % [retries])
	box.free()
	SaveData.note_clear("easy")
	box = DifficultySelect.open(manager)
	await _frames(2)
	found = tiles.call(box)
	open_ = found.map(func(t): return t.clickable)
	if open_ != [true, true, false] or found[1].find_child("Stats", true, false).get_child_count() != 0:
		_fail("简单通关过一次：中等能选（没打过不写战绩），困难还锁着：%s" % [open_])
	var picked := []
	box.chosen.connect(func(id): picked.append(id))
	found[1].pressed.emit()
	await _frames(1)
	if picked != ["medium"] or is_instance_valid(box) and not box.is_queued_for_deletion():
		_fail("点中等应选中等、关掉这一层：%s" % [picked])
	GameSettings.dev_mode = true
	box = DifficultySelect.open(manager)
	await _frames(2)
	if tiles.call(box).any(func(t): return not t.clickable):
		_fail("开发模式下三档都能选")
	box.free()
	GameSettings.dev_mode = dev
	if saved:
		TestFiles.write(SaveData.path, saved)
	else:
		DirAccess.remove_absolute(SaveData.path)
	SaveData.load()


## 对手的信息遮住了：玩家看得到的阵容（FoeRow.seen）、选对手的一层（未知的牌、"顺序未知"）、选了之后对手那一行的头像
func _check_masked() -> void:
	var five := "tiger+wooden_sword / soldier / pixie+halo / sludge / butterfly+halo"
	var full := AdventureRun.lineup_of(five)
	var foe := {"code": five, "view": "half"}
	var hidden := [CardFace.UNKNOWN, ""]
	if FoeRow.seen(foe) != full.slice(0, 3) + [hidden, hidden]:
		_fail("前一半：5 个人看得到前 3 个，后 2 个是未知的牌：%s" % [FoeRow.seen(foe)])
	if FoeRow.seen({"code": "soldier / pixie", "view": "half"}) != [["soldier", ""], hidden]:
		_fail("前一半：2 个人看得到前 1 个")
	foe["view"] = "equip"
	var equips := FoeRow.seen(foe).map(func(u): return u[1])
	if equips != [CardFace.UNKNOWN, "", CardFace.UNKNOWN, "", CardFace.UNKNOWN] or FoeRow.seen(foe)[0][0] != "tiger":
		_fail("装备未知：带着装备的装备是未知，角色照常：%s" % [equips])
	foe.merge({"view": "order", "order": [4, 2, 0, 3, 1]}, true)
	if FoeRow.seen(foe) != [full[4], full[2], full[0], full[3], full[1]]:
		_fail("顺序未知：按打乱的顺序摆")
	foe["view"] = "all"
	if FoeRow.seen(foe) != full:
		_fail("全部：照原样")
	# 选对手的一层：弱的前一半、强的顺序未知
	run.foes = [WEAK.duplicate(), STRONG.duplicate()]
	run.foes[0].merge({"code": five, "view": "half"}, true)
	run.foes[1].merge({"view": "order", "order": [2, 0, 1]}, true)
	page.refresh()
	page._on_start_pressed()
	await _frames(2)
	var layers := page.find_children("*", "PickLayer", true, false)
	if layers.size() != 1:
		_fail("点“选对手”应打开选对手的一层")
		return
	var rows: Array = layers[0]._rows
	var unknown: Array = rows.map(func(row): return row.cards.filter(func(c): return c and c.get_meta("face").is_unknown()).size())
	var fronts: Array = rows.map(func(row): return [row.front.name == "OrderTag", row.front.find_children("*", "Label", true, false)[0].text])
	if unknown != [2, 0] or fronts != [[false, "ui.board.front"], [true, "ui.difficulty.view_order"]]:
		_fail("选对手的一层：前一半的后 2 张是未知的牌，顺序未知的第一张上面是“顺序未知”的牌子：%s %s" % [unknown, fronts])
	for layer in layers:
		layer.free()
	run.picked = 0
	page.refresh()
	await _frames(1)
	var pill: Control = page.battle.foe_row.get_child(0)
	var units: Array = pill.get_child(0).get_child(1).get_children()
	if units.size() != 5:
		_fail("选了之后对手那一行的头像：5 个（人数看得出来），实际 %d" % units.size())
	run.picked = -1
	run._save()


## 收起商店后细栏下面的对方一排（FoeStrip，设置是"商店和对手"）：没选时每个对手一个框（牌子、奖励、"选对手"、头像），精英的回合一个框居中，按看法遮挡、
## 顺序未知的牌子；点"选对手"就是选定，换成一排紧凑卡、和我方的列对齐，我方的牌不动；设置改成"更大的牌"就没有这一排、牌更大
func _check_foe_strip() -> void:
	var five := "tiger+wooden_sword / soldier / pixie+halo / sludge / butterfly+halo"
	run.foes = [WEAK.merged({"code": five, "view": "half"}, true), STRONG.merged({"code": five, "view": "order", "order": [4, 2, 0, 3, 1]}, true)]
	page.refresh()
	var strip: FoeStrip = page.foe_strip
	if strip.visible:
		_fail("商店展开时不应有对方一排")
	GameSettings.collapsed_view = "foe"
	page.set_collapsed(true)
	await _frames(1)
	var badges := func(node: Node) -> Array:
		return node.find_children("*", "TierBadge", true, false).map(func(b): return b.find_children("*", "Label", true, false)[0].text)
	if not strip.visible or strip.groups.size() != 2 or not strip.cards.is_empty():
		_fail("收起商店、没选对手：两个框，实际 %s %s" % [strip.visible, strip.groups.size()])
		page.set_collapsed(false)
		return
	var shown: Array = strip.groups.map(func(g): return g.units.map(func(u): return u.get_meta("unit")))
	if shown != run.foes.map(FoeRow.seen) or strip.groups.map(func(g): return g.tag != null) != [false, true]:
		_fail("两个框的头像应按各自的看法画，只有顺序未知的有牌子：%s" % [shown])
	if strip.groups.map(func(g): return badges.call(g.panel)) != [["ui.adventure.tier_normal"], ["ui.adventure.tier_strong"]] \
			or strip.groups.map(func(g): return g.panel.find_children("WinMark", "", true, false).size()) != [0, 1]:
		_fail("两个框应写普通、强敌，只有强敌的奖励盖“胜”")
	var detail := _tap_unit(strip.groups[0].units[0], page)
	if not _unit_detail_ok(detail, ["tiger", "wooden_sword"]):
		_fail("点头像应打开这张牌的细看")
	if detail:
		detail.free()
	if _tap_unit(strip.groups[0].units[4], page) != null:
		_fail("未知的牌点了不应打开细看")
	# 选定：我方的牌不动，对方换成一排紧凑卡
	var places := func() -> Array:
		return [page.slots.map(func(s): return [s.position, s.size]), page.hand.row_rect(), page.board.lineup_scale]
	var before: Array = places.call()
	strip.groups[1].button.pressed.emit()
	await _frames(1)
	if run.picked != 1 or not strip.groups.is_empty() or strip.cards.size() != 5 or places.call() != before:
		_fail("点“选对手”应直接选定、换成一排牌，我方的牌不动：选了 %d，%d 张" % [run.picked, strip.cards.size()])
	for k in strip.cards.size():
		var face: CardFace = strip.cards[k].get_meta("face")
		if not face.compact or not is_equal_approx(face.display_scale, page.board.lineup_scale) \
				or not is_equal_approx(strip.cards[k].get_rect().get_center().x, page.slots[k].position.x):
			_fail("对方第 %d 张应是紧凑卡、和我方的列对齐、同一个缩放" % [k + 1])
	if strip.order_box == null or strip.order_tag == null or strip.mark.get_child_count() != 1:
		_fail("选了顺序未知的对手：虚线框和“顺序未知”，不写“对方交战位”")
	elif strip.order_tag.get_global_rect().position.y < page.shop_frame.bar.get_global_rect().end.y:
		_fail("“顺序未知”的牌子不应顶到商店的细栏")
	_tap(strip.cards[0])
	var details: Array = page.find_children("*", "CardDetail", true, false)
	if details.size() != 1 or details[0].card_id != "butterfly":
		_fail("点对方的牌应打开细看")
	for d in details:
		d.free()
	# 选了只看得到前一半的
	run.picked = 0
	page.refresh()
	await _frames(1)
	if strip.cards.map(func(c): return c.get_meta("face").is_unknown()) != [false, false, false, true, true] \
			or strip.order_box != null or strip.mark.get_child_count() != 2:
		_fail("选了前一半的对手：后 2 张是未知的牌，写“对方交战位”")
	# 改设置（从齿轮菜单打开设置，关掉时重新布局）："更大的牌"没有对方一排，牌更大；"完整对手"没有细栏，改回来细栏又有了
	for view in ["cards", "full", "foe"]:
		var menu: GameMenu = page.open_menu()
		var settings := menu.open_settings()
		settings.find_children("*", "SettingsScene", true, false)[0].set_collapsed_view(view)
		settings.close()
		await _frames(1)
		menu.close()
		await _frames(1)
		for picked in [0, -1]:
			run.picked = picked
			page.refresh()
			var bigger: bool = page.board.lineup_scale > before[2] or page.hand.row_rect().size.y > before[1].size.y
			if page.shop_frame.bar.visible != (view != "full") or page.shop_frame.minis.any(func(m): return m.visible != (view != "full")) \
					or page.econ.visible != (view != "full") or page.econ_tag.visible != (view == "full"):
				_fail("收起商店后显示 %s：细栏、简写、经济区%s" % [view, "应没有，换成金币和等级" if view == "full" else "应都在"])
			if strip.visible != (view != "cards") or view != "full" and bigger != (view == "cards"):
				_fail("收起商店后显示 %s、选了 %d：对方一排 %s，牌%s变大" % [view, picked, strip.visible, "" if bigger else "没有"])
	# 精英的回合：一个框，和平时一样宽，居中
	var width: float = strip.groups[0].panel.size.x
	run.foes = [STRONG.merged({"tier": "elite", "pack": "", "gold": 0, "elite": "elite"}, true)]
	page.refresh()
	await _frames(1)
	var middle: float = (page.slots[0].position.x + page.slots[6].position.x) / 2
	if strip.groups.size() != 1 or badges.call(strip.groups[0].panel) != ["ui.adventure.tier_elite"] \
			or not is_equal_approx(strip.groups[0].panel.size.x, width) or not is_equal_approx(strip.groups[0].panel.get_rect().get_center().x, middle):
		_fail("精英的回合应是一个框、和平时一样宽、居中")
	page.set_collapsed(false)
	GameSettings.collapsed_view = "full"
	await _check_full_strip()
	_set_foes()


## 收起商店后显示"完整对手"：没有细栏，对方是和我方队列一样大的完整的卡、列对齐（不看紧凑模式），上面右边是金币和等级；
## 没选时框只包住牌子和头像、在这一排里上下居中；待选的牌来了照样自动展开
func _check_full_strip() -> void:
	var strip: FoeStrip = page.foe_strip
	var tag: EconTag = page.econ_tag
	var seven := " / ".join(range(7).map(func(_i): return "soldier+iron_sword"))
	run.foes = [WEAK.duplicate(), STRONG.merged({"code": seven, "view": "half"}, true)]
	run.picked = -1
	page.refresh()
	if tag.visible:
		_fail("商店展开时不应有那一小块金币和等级")
	var compact := GameSettings.compact
	GameSettings.compact = true
	page.set_collapsed(true)
	await _frames(1)
	var card_h: float = page.slots[0].size.y
	var places := func() -> Array:
		return [page.slots.map(func(s): return [s.position, s.size]), page.hand.row_rect(), page.board.lineup_scale, tag.position]
	var before: Array = places.call()
	if page.shop_frame.bar.visible or not tag.visible or strip.groups.size() != 2:
		_fail("完整对手、没选：没有细栏，有金币和等级，两个框")
	for group in strip.groups:
		var box: Rect2 = group.panel.get_rect()
		var last: Rect2 = group.units[0].get_rect()
		if box.size.y >= card_h - 1 or not is_equal_approx(box.get_center().y, strip._top + card_h / 2) or box.size.y - last.end.y > 30:
			_fail("框应只包住牌子和头像、在对方那一排里上下居中，实际 %s（这一排 %s 高 %s）" % [box, strip._top, card_h])
	strip.groups[1].button.pressed.emit()
	await _frames(1)
	if run.picked != 1 or strip.cards.size() != 7 or places.call() != before:
		_fail("完整对手：点“选对手”换成一排完整的卡，我方的牌不动")
	for k in strip.cards.size():
		var card: Control = strip.cards[k]
		var face: CardFace = card.get_meta("face")
		if face.compact or not is_equal_approx(face.display_scale, page.board.lineup_scale) or not card.size.is_equal_approx(page.slots[k].size) \
				or not is_equal_approx(card.get_rect().get_center().x, page.slots[k].position.x) or face.is_unknown() != (k >= 4):
			_fail("完整对手：第 %d 张应是完整的卡、和我方的卡位一样大、对齐，前一半以外是未知的牌" % [k + 1])
	if not is_equal_approx(tag.get_rect().end.x, strip.cards[6].get_rect().end.x) or tag.get_rect().end.y > strip.cards[6].position.y \
			or tag.get_rect().intersects(strip.mark.get_rect()) or tag.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("金币和等级应在对方那一排上面的右边、不能点，实际 %s" % tag.get_rect())
	var gold := state.gold
	state.gold += 7
	page.refresh()
	if state.gold != gold + 7 or tag.gold != str(state.gold) or tag.level != tr("ui.shop.level_n") % state.level:
		_fail("金币和等级应跟着变：%s %s，实际 %s %s" % [state.gold, state.level, tag.gold, tag.level])
	state.gold = gold
	GameSettings.compact = compact
	run.picked = -1
	page.set_collapsed(false)


## 这个回合的两个对手换成数得清的（存进存档点，重来、读档都是它们）
func _set_foes() -> void:
	run.foes = [WEAK.duplicate(), STRONG.duplicate()]
	run._save()
	page.refresh()


## 场上只放这几个角色（从牌库拿，直接摆上去：不经过手牌，手里有两张同样的也不会合成掉）
func _field(ids: Array) -> void:
	for i in RunState.LINEUP_SIZE:
		if state.lineup_slots[i]:
			state._lose([RunState.LINEUP, i], CardPool.RETURN)
	for i in ids.size():
		state.pool.take(ids[i])
		state.lineup_slots[i] = RunState.new_item(ids[i])
	page.refresh()


## 手里、场上都没有，牌库里还有的 n 种角色（按序号）：拿一两张不会凑够三张合成
func _unowned(n: int) -> Array:
	return CardDB.ids("character").filter(func(c): return state.owned(c) == 0 and state.pool.left(c) > 0).slice(0, n)


## 选对手的一层里点"选这个"
func _pick(i: int) -> void:
	page._on_start_pressed()
	await _frames(1)
	var layers := page.find_children("*", "PickLayer", true, false)
	if layers.size() != 1:
		_fail("点“选对手”应打开选对手的一层")
		return
	layers[0].find_child("Pick%d" % i, true, false).pressed.emit()
	await _frames(1)
	if run.picked != i:
		_fail("选第 %d 个对手没选上：%s，待选 %s %s" % [i, run.can_pick(i), state.pending_talents, state.pending_cards])


## 开战，打完点结束时的一个按钮
func _battle(button: String) -> int:
	if page.battle.start_button.disabled:
		_fail("选了对手、场上有角色时“开始战斗”应能按")
	page._on_start_pressed()
	return await _finish_battle(manager, button)


## 第 1 回合：主按钮是"选对手"、对手那一行是两个对手的奖励（弱的只有卡包；强的卡包盖着"胜"、后面金币）；选弱的，按钮变成"开始战斗"；
## 打赢点"继续"：第 2 回合、卡包进手牌
func _check_win() -> void:
	_set_foes()
	var row: Array = page.battle.foe_row.get_children().map(func(c): return String(c.name) if c.name == "Gold" else c.get_class())
	var marks: Array = page.battle.foe_row.get_children().map(func(c): return c.find_child("WinMark", false, false) != null)
	if page.battle.start_button.text != "ui.adventure.pick" or row != ["TextureRect", "Label", "TextureRect", "Gold"] \
			or marks != [false, false, true, false] or page.plaque.info.turn != run.player.turn:
		_fail("还没选对手：主按钮应是“选对手”、对手那一行是“卡包 或 卡包（盖着胜）金币”，实际 %s %s" % [row, marks])
	# 没选时点对手那一行等于点"选对手"
	page.battle.foe_row.pressed.emit()
	await _frames(1)
	var opened := page.find_children("*", "PickLayer", true, false)
	if opened.size() != 1 or opened[0].view:
		_fail("没选对手时点对手那一行应打开选对手的一层")
	for layer in opened:
		layer.free()
	_field(["erlang"])
	await _pick(0)
	if run.picked != 0 or page.battle.start_button.text != "ui.battle.start" or page.battle.view_button.disabled or page.battle.foe_row.disabled:
		_fail("选了对手：主按钮应是“开始战斗”、查看对手和对手那一行能按")
	# 选了之后点对手那一行是查看对手（只有选定的那一排）
	page.battle.foe_row.pressed.emit()
	await _frames(1)
	opened = page.find_children("*", "PickLayer", true, false)
	if opened.size() != 1 or not opened[0].view:
		_fail("选了对手之后点对手那一行应打开查看对手")
	# 最下面我方的头像：点一下是这个单位的细看
	var own: Array = _units_in(opened[0]) if opened else []
	var detail: CardDetail = _tap_unit(own[0], page) if own else null
	if own.size() != state.lineup().size() or not _unit_detail_ok(detail, state.lineup()[0]):
		_fail("选对手那一层我方的头像：点一下应打开这个单位的细看")
	if detail:
		detail.free()
	for layer in opened:
		layer.free()
	var winner := await _battle("Continue")
	run = AdventureRun.current
	page = manager.current_scene
	if winner != 2 or state.turn != 2 or run.results != ["win"]:
		_fail("打赢点继续应进入第 2 回合，实际胜负 %d、第 %d 回合、结果 %s" % [winner, state.turn, run.results])
	if not state.hand.any(func(item): return item.card == "beast_low") or not page.board.hand_node.player_hand.any(func(c): return c.card_id == "beast_low"):
		_fail("赢到的卡包应进手牌")


## 点一下手牌的牌打开的细看面板和它的按钮（文字 -> 按钮）；没打开是 null
func _detail(card) -> Dictionary:
	page.board.tap_card(card)
	var found := page.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
	if found.size() != 1:
		return {}
	var buttons := {}
	for button in found[0].find_children("*", "UiButton", true, false):
		buttons[button.text] = button
	return buttons


## 卡包：点一下打开细看面板，里面是"打开"、"卖出 +0"；双击就是打开；打开播动画（逻辑先生效，牌藏着）；跳过后三张露出来，占着商店的位置，
## 选对手灰着，对手那一行能点、那一层只能看（"先选完牌"）；没选完再开一包：摆着的淡出，新开的照样飞出来、盖在上面，
## 选完露出先开的那包；选一张进手牌
func _check_pack() -> void:
	var board: BuildBoard = page.board
	var card = board.hand_node.player_hand.filter(func(c): return c.card_id == "beast_low")[0]
	var buttons := _detail(card)
	var sell := tr("ui.shop.sell_action") % 0
	if buttons.keys() != ["ui.item.open", sell] or buttons["ui.item.open"].disabled or buttons[sell].disabled:
		_fail("点一下卡包应打开细看面板，里面是“打开”“卖出 +0”，实际 %s" % [buttons.keys()])
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.close()
	await _frames(1)
	var double: Callable = board.default_action(card)
	if double.get_method() != "use_item":
		_fail("双击效果牌应是用掉它")
	var shop_before: Array = board.shop_cards.filter(func(c): return c != null and is_instance_valid(c))
	double.call()
	# 卡包落到中间、牌飞出的那一闪各排一个声音，都提前各自的落点
	var cues: Array = Audio._node._queue.map(func(item): return [item.id, snappedf(item.left + Audio.lead(item.id), 0.001)])
	if cues != [["drop", snappedf(PackFx.FALL, 0.001)], ["refresh", snappedf(PackFx.FALL + PackFx.SHAKE, 0.001)]]:
		_fail("打开卡包的声音应对着落下和飞出，实际 %s" % [cues])
	await _frames(1)
	var fx := page.find_children("*", "PackFx", true, false)
	if fx.size() != 1 or state.pending_cards.size() != 1 or board.pending_cards.size() != 3 or board.pending_cards.any(func(c): return c.visible):
		_fail("打开卡包应播动画，摆出来的三张先藏着")
		return
	if shop_before.is_empty() or shop_before.any(func(c): return not is_instance_valid(c) or c.is_queued_for_deletion()) or not page.shop_frame.visible:
		_fail("点了打开商店的牌和底板应跟着暗层淡出，不先消失")
	# 落定的一刻：飞的就是待选的牌，和平时同样大小、同一位置、不歪，下面的"已有 N"还没出来
	var anim: PackFx = fx[0]
	anim._tween.pause()
	anim._tween.custom_step(PackFx.FALL + PackFx.SHAKE + PackFx.FLY + 0.01)
	var sizes := board.pending_cards.map(func(c): return c.face.get_size() * c.scale)
	var at_land := board.pending_cards.map(func(c): return [c.position, c.rotation, c.visible])
	if not anim.landed() or at_land != board.pending_centers.map(func(p): return [p, 0.0, true]) \
			or sizes != board.pending_cards.map(func(_c): return Vector2(CardFace.WIDTH, BoardLayout.card_height(1, false)) * board.shop_scale) \
			or board.pending_cards.any(func(c): return c.offer.modulate.a > 0):
		_fail("落定时应和平时同样大小、同一位置，“已有 N”随后才出来，实际 %s、大小 %s，应为 %s" % [at_land, sizes, board.pending_centers])
	anim._tween.custom_step(PackFx.END)
	await _frames(1)
	if is_instance_valid(anim) and not anim.is_queued_for_deletion():
		_fail("收尾淡出之后动画应结束")
	if board.pending_cards.map(func(c): return [c.position, c.z_index, c.z_as_relative]) != board.pending_centers.map(func(p): return [p, 0, true]):
		_fail("播完牌应留在原处、放回原来的图层")
	if not page.pending_panel.visible or page.pending_panel.modulate.a < 1 or shop_before.any(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion()) \
			or page.shop_frame.visible or page.shop_frame.modulate.a < 1:
		_fail("播完待选的那一块占着商店的位置，商店的牌去掉")
	if not page.battle.start_button.disabled or not page.econ.refresh_button.disabled or not page.fold_button.disabled:
		_fail("没选完时选对手（主按钮）、刷新、收起商店应灰着")
	await _check_view_only("ui.adventure.cards_first")
	# 没选完再开一包：摆着的那几张跟着暗层淡出，新开的照样飞出来，盖在上面
	var first: Array = state.card_offer().cards.duplicate()
	var under_nodes: Array = board.pending_cards.duplicate()
	state.gain("star_1")
	page.refresh()
	await _frames(1)
	page.use_item(board.hand_node.player_hand.filter(func(c): return c.card_id == "star_1")[0])
	await _frames(1)
	var again := page.find_children("*", "PackFx", true, false).filter(func(f): return not f.is_queued_for_deletion())
	if again.size() != 1 or state.pending_cards.size() != 2 or board.pending_cards.size() != state.card_offer().cards.size() \
			or board.pending_cards.any(func(c): return c.visible) or under_nodes.any(func(c): return not is_instance_valid(c) or c.is_queued_for_deletion()):
		_fail("没选完再开一包也应播动画、新开的牌飞出来，摆着的那几张跟着暗层淡出")
		return
	again[0]._tween.custom_step(PackFx.length() + 0.01)
	await _frames(2)
	if under_nodes.any(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion()) or not board.pending_cards.all(func(c): return c.visible):
		_fail("播完摆着的那几张去掉，新开的露出来")
	page.choose_pending(0)
	await _frames(1)
	if state.card_offer().get("cards", []) != first or board.pending_cards.map(func(c): return c.pending_id) != first:
		_fail("选完新开的应露出先开的那包：%s" % [state.card_offer()])
	var chosen: String = state.card_offer().cards[1]
	var count := state.hand.size()
	page.choose_pending(1)
	await _frames(1)
	if state.waiting() or not state.hand.any(func(item): return item.card == chosen or CardDB.base_id(item.card) == chosen) or board.pending_cards:
		_fail("选一张应进手牌、商店回来，手牌 %d → %d" % [count, state.hand.size()])
	if page.pending_panel.visible or page.battle.start_button.disabled:
		_fail("选完之后选对手应能按")


## 效果牌的拖动：在手牌那一排里是挪位置；拖出这一排是整屏的"松开就使用"，右下角的卖出区（+0）在它前面；
## 不能用时是灰的"现在不能用"，松手弹回手牌
func _check_item_drag() -> void:
	var board: BuildBoard = page.board
	state.gain("level_up")
	page.refresh()
	var card = board.hand_node.player_hand.filter(func(c): return c.card_id == "level_up")[0]
	board.start_drag(card)
	board.drag_to(Vector2(board.hand_zone.position.x + 2, board.hand_zone.get_center().y))
	board.finish_drag()
	await _frames(1)
	if state.hand[0].card != "level_up":
		_fail("效果牌拖到手牌那一排最左边应排到第一张，实际 %s" % [state.hand])
	card = board.hand_node.player_hand[0]
	board.start_drag(card)
	board.drag_to(board.slots[0].global_position)
	var hot: Dictionary = board.layer.hot if board.layer else {}
	var zones: Array = board.layer.zones if board.layer else []
	var sell_zone := zones.filter(func(z): return z.style == "sell")
	if hot.get("style") != "use" or hot.get("label") != "ui.drop.use" or sell_zone.size() != 1 or sell_zone[0].price != 0 or zones.find(sell_zone[0]) > zones.find(hot):
		_fail("效果牌拖出手牌那一排应是整屏的“松开就使用”，卖出区（+0）排在它前面，实际 %s" % [hot.get("label")])
	board.cancel_drag()
	state.blocked.append("level_up")
	board.start_drag(card)
	board.drag_to(board.slots[0].global_position)
	hot = board.layer.hot if board.layer else {}
	if hot.get("style") != "use_off" or hot.get("label") != "ui.drop.cannot_use":
		_fail("不能用的效果牌拖出手牌那一排应写“现在不能用”，实际 %s" % [hot.get("label")])
	var hand := state.hand.duplicate(true)
	board.finish_drag()
	await _frames(1)
	if state.hand != hand or board.layer != null:
		_fail("不能用的效果牌松手应弹回手牌")
	state.blocked.erase("level_up")


## 第 2 回合：选强的；输了有三个按钮（调整阵容、重来这回合、继续）：简单不限次数，上面不写还能重打几次；"继续"上画生命 −1、金币 +7；
## 强的没赢，卡包灰掉、划掉。点"调整阵容"：回到开战前（阵容、手牌、金币、商店和开战时一样，卡牌重新摆），再开战结果相同；
## 点"重来这回合"：回到选定那一刻（之后的操作退回）；换成有次数的（3 次）：上面写还能重打几次，用完了两种重来灰着，
## 那一句换成"这一回合的次数用完了"，点"继续"：第 3 回合、生命少 1
func _check_retry_and_continue() -> void:
	_set_foes()
	await _pick(1)
	var at_pick: String = JSON.stringify(run.to_dict())
	state.gold += 7
	state.sort_hand()
	page.refresh()
	var at_battle: String = JSON.stringify(run.to_dict())
	var winner := await _battle("Rewind")
	run = AdventureRun.current
	page = manager.current_scene
	if winner != 1 or JSON.stringify(run.to_dict()) != _used(at_battle, 1) or page.board.hand_node.player_hand.size() != state.hand.size():
		_fail("输了调整阵容应回到开战前那一刻、卡牌按新的状态摆")
	if run.picked != 1 or page.battle.start_button.text != "ui.battle.start" or JSON.stringify(run.snapshot) != _used(at_pick, 1):
		_fail("调整阵容之后还是选定的那个对手，存档点只记上用掉的次数")
	var ending := await _ending()
	var buttons: Array = ending.buttons.map(func(b): return String(b.name))
	if ending.winner != winner or buttons != ["Rewind", "Retry", "Continue"] or ending.buttons.any(func(b): return b.disabled):
		_fail("调整阵容之后再开战结果应相同，按钮是调整阵容、重来这回合、继续，都能按，实际 %s" % [buttons])
	var paid: bool = ending.buttons.size() == 3 and ending.buttons[2].find_child("Gold", true, false) != null
	if ending.hint != "" or not paid or not ending.reward or not ending.lost:
		_fail("简单不限次数：上面不写还能重打几次；“继续”上画金币；强的没赢，卡包灰掉、划掉：%s %s %s %s" % [ending.hint, paid, ending.reward, ending.lost])
	ending.buttons[1].pressed.emit()
	await _frames(4)
	run = AdventureRun.current
	page = manager.current_scene
	if winner != 1 or JSON.stringify(run.to_dict()) != _used(at_pick, 2) or page.board.hand_node.player_hand.size() != state.hand.size():
		_fail("输了重来应回到选定对手那一刻、卡牌按新的状态摆")
	if run.picked != 1 or page.battle.start_button.text != "ui.battle.start":
		_fail("重来之后还是选定的那个对手")
	# 有次数的难度（这里 3 次）
	run.config.adventure.retries = 3
	ending = await _ending()
	if ending.hint != tr("ui.adventure.retries_left") % 1:
		_fail("用了两次、一共 3 次：按钮上面应写“还能重打 1 次”，实际 %s" % ending.hint)
	await _check_battle_replay()
	ending.buttons = manager.get_node("main").ending_buttons()
	ending.buttons[0].pressed.emit()
	await _frames(4)
	run = AdventureRun.current
	page = manager.current_scene
	var life := state.life
	ending = await _ending()
	var spent: Array = ending.buttons.map(func(b): return [String(b.name), b.disabled])
	if spent != [["Rewind", true], ["Retry", true], ["Continue", false]] or ending.hint != tr("ui.adventure.retries_out"):
		_fail("次数用完了再输：两种重来灰着，只能继续，上面写“这一回合的次数用完了”，实际 %s %s" % [spent, ending.hint])
	run.config.adventure.retries = null
	ending.buttons[2].pressed.emit()
	await _frames(4)
	run = AdventureRun.current
	page = manager.current_scene
	if state.turn != 3 or state.life != life - 1 or run.results != ["win", "loss"] or page.plaque.info.life != state.life:
		_fail("输了继续应进入第 3 回合、生命少 1，实际第 %d 回合、生命 %d" % [state.turn, state.life])


## 最后一个回合只有一个首领：对手那一行是"首领"的小牌子、"胜"和通关的王冠，选对手的一层只有一排（"首领"）；
## 首领打不过（换成三个二郎神）时：两种重来、"再战"（画生命 −1、金币 +7）、"结束这一局"；点再战：扣 1 点生命、给 7 金币、次数回满、
## 回到选定对手那一刻；只剩 1 点生命时没有再战（点重来这回合回去）
func _check_boss() -> void:
	page.refresh()
	await _frames(1)
	var boss: Dictionary = run.foes[0]
	var row_badges: Array = page.battle.foe_row.find_children("*", "TierBadge", true, false)
	var row_text: Array = row_badges[0].find_children("*", "Label", true, false).map(func(l): return l.text) if row_badges else []
	if run.foes.size() != 1 or AdventureRun.foe_kind(boss) != "boss" or row_text != ["ui.adventure.tier_boss"] \
			or page.battle.foe_row.get_child_count() != 2 or page.battle.foe_row.get_child(1).find_child("WinMark", false, false) == null:
		_fail("最后一个回合只有一个首领，对手那一行是“首领”的小牌子、“胜”和王冠：%s %s" % [run.foes.size(), row_text])
	var layer: PickLayer = page.open_pick()
	await _frames(1)
	if layer._rows.size() != 1 or layer.find_child("Pick0", true, false) == null or layer.find_child("Pick1", true, false) != null:
		_fail("选对手的一层只有首领一排")
	layer.close()
	await _frames(1)
	boss.code = STRONG.code
	boss.view = "all"
	run._save()
	_field(["soldier"])
	await _pick(0)
	run.retries_used = 1
	var life := state.life
	var gold := state.gold
	var at_pick: Dictionary = run.to_dict()
	var ending := await _ending()
	var names: Array = ending.buttons.map(func(b): return String(b.name))
	var paid: bool = ending.buttons.size() == 4 and ending.buttons[2].find_child("Gold", true, false) != null
	if ending.winner != 1 or names != ["Rewind", "Retry", "Rematch", "End"] or ending.hint != "" or not paid or ending.reward:
		_fail("首领打输了：两种重来（简单不写次数）、再战（画金币）、结束这一局，没有卡包，实际 %s %s %s" % [names, ending.hint, paid])
	await _frames(2)
	var ui: Control = manager.get_node("main")
	var row: Rect2 = ui._buttons.get_global_rect()
	if absf(row.get_center().x - ui.size.x / 2) > 1 or absf(ui.find_child("Replay", true, false).get_global_rect().get_center().x - ui.size.x / 2) > 1:
		_fail("首领打输了：四个按钮和“回放”应在页面正中，实际按钮 %s" % row)
	if ending.buttons.size() == 4:
		ending.buttons[2].pressed.emit()
	await _frames(4)
	run = AdventureRun.current
	page = manager.current_scene
	at_pick.player.life = life - 1
	at_pick.player.gold = gold + 7
	at_pick.retries_used = 0
	if JSON.stringify(run.to_dict()) != JSON.stringify(at_pick) or JSON.stringify(run.snapshot) != JSON.stringify(at_pick) \
			or page.battle.start_button.text != "ui.battle.start" or page.plaque.info.life != life - 1:
		_fail("再战：扣 1 点生命、给 7 金币、次数回满，回到选定对手那一刻（存档），实际生命 %d、金币 %d、用了 %d 次" % [state.life, state.gold, run.retries_used])
	state.life = 1
	ending = await _ending()
	names = ending.buttons.map(func(b): return String(b.name))
	if names != ["Rewind", "Retry", "End"]:
		_fail("只剩 1 点生命时没有再战，实际 %s" % [names])
	if names.has("Retry"):
		ending.buttons[1].pressed.emit()
	await _frames(4)
	run = AdventureRun.current
	page = manager.current_scene


## 回放这一场：对局状态、重来的次数不变，不记进对局记录、不存档
func _check_battle_replay() -> void:
	var ops := []
	var on_op := run.on_op
	run.on_op = func(op: String, args: Array, events: Array) -> void:
		ops.append(op)
		on_op.call(op, args, events)
	var files := func() -> Array: return [RunSave.path, RunRecord.current_path()].map(FileAccess.get_file_as_string)
	var before := [JSON.stringify(run.to_dict()), run.retries_left(), files.call()]
	await _replay_twice(manager, "冒险输了")
	run.on_op = on_op
	if ops or [JSON.stringify(run.to_dict()), run.retries_left(), files.call()] != before or AdventureRun.current != run:
		_fail("回放不应动对局状态、重来的次数、对局记录和存档：多了操作 %s，还能重打 %d 次" % [ops, run.retries_left()])


## 存档的内容（JSON 的文字）换上用掉的重来次数 n
func _used(text: String, n: int) -> String:
	return text.replace("\"retries_used\":0", "\"retries_used\":%d" % n)


## 开战（这一页的主按钮是"开始战斗"），跳到结束：{winner, buttons: 结束时的按钮, hint: 两种重来上面的那一句（没有是 ""），
## reward: 原因后面有没有卡包, lost: 卡包灰掉、划掉了没有, gold: 卡包后面有没有金币}
func _ending() -> Dictionary:
	page._on_start_pressed()
	await _frames(2)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	battle_manager._on_skip_button_pressed()
	while battle_manager.winner == 0:
		await runner.process_frame
	var ui: Node = manager.get_node("main")
	var hint: Label = ui._buttons.find_child("Hint", true, false)
	return {"winner": battle_manager.winner, "buttons": ui.ending_buttons(), "hint": hint.text if hint else "", "reward": ui._reward.visible,
		"lost": ui._reward.get_meta("lost", false), "gold": ui._gold.visible}


## 一块"天赋"（名字 Talents）里的徽章（座和额外的天赋；概况里"额外"那一行不算）：每个的天赋 id（座是空的）
func _badges(node: Node) -> Array:
	var block := node.find_child("Talents", true, false)
	if block == null:
		return []
	var extras := block.find_child("Extras", true, false)
	return block.find_children("*", "TalentBadge", true, false).filter(func(b): return extras == null or not extras.is_ancestor_of(b)) \
		.map(func(b): return b.talent)


## 选了的天赋：左下角牌子上那个座是它的徽章；PC 悬停在徽章上出小牌子（说明），移开收起；概况里是徽章和说明，没到的是座
func _check_talent_shown() -> void:
	var id: String = state.talents[0].id
	var plaque: RunPlaque = page.plaque
	plaque.queue_redraw()
	await _frames(1)
	if plaque._seats.map(func(seat): return seat[1]) != run.talent_seats() or run.talent_seats()[0] != id:
		_fail("牌子上第 1 个座应是选了的天赋，实际 %s" % [plaque._seats.map(func(seat): return seat[1])])
		return
	var motion := InputEventMouseMotion.new()
	motion.position = plaque._seats[0][0].get_center()
	plaque._gui_input(motion)
	var tip := plaque.find_child("TalentTip", true, false)
	if tip == null or not TalentDB.desc(id) in tip.find_children("*", "Label", true, false).map(func(l): return l.text):
		_fail("PC 悬停在牌子上的天赋应出小牌子，写它的说明")
	motion.position = plaque._seats[1][0].get_center()
	plaque._gui_input(motion)
	await _frames(1)
	if plaque.find_child("TalentTip", true, false):
		_fail("移到没拿到的座上，小牌子应收起")
	var status: RunStatus = page.open_status()
	await _frames(2)
	if _badges(status) != run.talent_seats() or not TalentDB.desc(id) in status.find_children("*", "Label", true, false).map(func(l): return l.text):
		_fail("概况里的天赋应是徽章和说明，没到的是座：%s" % [_badges(status)])
	status.close()
	await _frames(1)


## 事件的点选目标（熔炼）：提示那一行右边有叉、不挡能选的目标；选了第一张，它用青色的框包着（排在最前面的 chosen 区域，不写字），
## 能选的第二张照旧；再点它是不要它、重新选第一张；点叉是整个取消：回到事件的弹窗，状态和点"选两张牌"之前逐项相同。
## 查完放弃这个事件。效果牌的点选目标也有叉，点了取消
func _check_event_pick() -> void:
	page.refresh(state.offer_events(["smelt", "supply"]).events)
	await _frames(2)
	page.flow.event_layer.chose.emit(0)
	await _frames(1)
	var before := run.to_dict()
	page.flow.event_layer.stepped.emit(0)
	await _frames(1)
	var board: BuildBoard = page.board
	if board.picker == null:
		_fail("熔炼点“选两张牌”应进入点选目标")
		return
	if board.picker.close_button == null or board.picker.zones.any(func(z): return z.rect.intersects(board.picker._hint_row)):
		_fail("点选目标的提示右边应有叉，提示不挡能选的目标")
	if board.picker.zones.any(func(z): return not z.label in ["ui.pick.choose", ""]):
		_fail("事件的点选目标，卡上写“选这张”：%s" % [board.picker.zones.map(func(z): return z.label)])
	var zone: Dictionary = board.picker.zones.filter(func(z): return board.picker.zone_at(z.rect.get_center()) == z)[0]
	var first: Array = zone.target
	board.pick_at(zone.rect.get_center())
	await _frames(2)
	var chosen: Array = board.picker.zones.filter(func(z): return z.style == "chosen") if board.picker else []
	if chosen.map(func(z): return z.target) != [first] or board.picker.zones[0].style != "chosen" or chosen[0].label != "" \
			or not board.picker.zones.any(func(z): return z.style == "slot"):
		_fail("熔炼选了第一张：它是青色框的区域（排在最前、不写字），后面是能选的第二张")
	board.pick_at(chosen[0].rect.get_center())
	await _frames(2)
	if board.picker == null or board.picker.zones.any(func(z): return z.style == "chosen") or board.picker._hint != "ui.pick.target":
		_fail("再点已选的那张：不要它，重新选第一张")
	board.pick_at(zone.rect.get_center())
	await _frames(2)
	board.picker.close_button.pressed.emit()
	await _frames(1)
	if board.picker != null or not page.flow.event_open():
		_fail("点提示上的叉应取消点选、回到事件的弹窗")
	if run.to_dict() != before:
		_fail("取消点选之后，状态应和点“选两张牌”之前逐项相同")
	page.apply(state.skip_event())
	await _frames(1)
	# 效果牌的点选目标：同一层，也有叉
	state.debug_item("copier_high")
	page.refresh()
	await _frames(1)
	board.aim_item(board.card_at([RunState.HAND, state.hand.size() - 1]))
	await _frames(1)
	if board.picker == null or board.picker.close_button == null:
		_fail("效果牌的点选目标也应有叉")
		return
	var close := board.picker.close_button
	if not board.picker.on_close(close.position + close.size / 2) or board.picker.zones.any(func(z): return board.picker.on_close(z.rect.get_center())):
		_fail("点在叉上算点叉，点在目标上不算")
	close.pressed.emit()
	await _frames(1)
	if board.picker != null or state.hand[-1].card != "copier_high":
		_fail("点效果牌点选目标的叉应取消，效果牌还在手里")
	page.apply(state.sell([RunState.HAND, state.hand.size() - 1]))
	await _frames(1)


## 额外的天赋：没有时牌子上没有"+N"、概况里没有"额外"；调试控制台给的一条（来源是调试）、t132 给的一条：徽章飞到"+N"，
## 落下之前不算，落下后是"+2"；PC 悬停在"+N"上，小牌子列出这两条；再加一条事件给的，概况里"额外"一行，三种来源各自的写法。
## 查完拿掉这几条，后面照常
func _check_extras() -> void:
	var plaque: RunPlaque = page.plaque
	var kept: Array = state.talents.duplicate(true)
	var gold := state.gold
	# 先拿掉已有的额外的天赋（选的天赋可能是 t132）
	state.talents = kept.filter(RunState.picked_talent)
	page.refresh()
	plaque.queue_redraw()
	await _frames(1)
	var status: RunStatus = page.open_status()
	await _frames(2)
	if plaque.extra_count() != 0 or plaque._extra_shown or status.find_child("Extras", true, false):
		_fail("没有额外的天赋时牌子上不应有“+N”，概况里不应有“额外”")
	status.close()
	var talents: ItemChooser = page.open_console().open_talents()
	talents.shown().filter(func(b): return not b.disabled)[0].pressed.emit()
	await _frames(1)
	page.refresh(TalentEngine.take(state, "t132", 2))
	await _frames(1)
	var extras := run.extra_talents()
	if extras.size() != 2 or extras[0].source != {"kind": "debug", "id": ""} or extras[1].source != {"kind": "talent", "id": "t132"} \
			or plaque.landing != 2 or plaque.extra_count() != 0:
		_fail("调试拿的、t132 给的是两条额外的天赋，飞过来时“+N”还不算它们：%s，在飞 %d" % [extras, plaque.landing])
		return
	await runner.create_timer(1.6).timeout
	await _frames(1)
	if plaque.landing != 0 or plaque.extra_count() != 2 or not plaque._extra_shown:
		_fail("落下之后牌子上应是“+2”，实际 %d" % plaque.extra_count())
	var motion := InputEventMouseMotion.new()
	motion.position = plaque._extra.get_center()
	plaque._gui_input(motion)
	var tip := plaque.find_child("TalentTip", true, false)
	var tip_text: Array = tip.find_children("*", "Label", true, false).map(func(l): return l.text) if tip else []
	if extras.any(func(e): return not TalentDB.desc(e.id) in tip_text) or tip.position.x < plaque._extra.end.x:
		_fail("PC 悬停在“+N”上，右边的小牌子应列出两条额外的天赋的说明")
	plaque._hover_talent("")
	TalentEngine.take(state, "t001", 1, {"kind": "event", "id": "devil"})
	status = page.open_status()
	await _frames(2)
	var sources: Array = ["Extra0", "Extra1", "Extra2"].map(func(n):
		var item := status.find_child(n, true, false)
		return " ".join(item.find_child("Source", true, false).find_children("*", "Label", true, false).map(func(l): return l.text)) if item else "")
	var badges: Array = ["Extra0", "Extra1", "Extra2"].map(func(n): return status.find_child(n, true, false).find_child("Source", true, false) \
		.find_children("*", "TalentBadge", true, false).map(func(b): return b.talent))
	var from := tr("ui.adventure.extra_from")
	if sources != ["%s %s" % [from, tr("ui.adventure.extra_from_debug")], "%s %s" % [from, tr("ui.adventure.extra_from_talent") % state.turn],
			"%s %s" % [from, EventDB.event_name("devil")]] or badges != [[], ["t132"], []]:
		_fail("概况里“额外”一行的来源：事件是图标和名字，天赋是小徽章和第几回合，调试写“调试”：%s %s" % [sources, badges])
	status.close()
	state.talents = kept
	state.pending_cards.clear()
	state.gold = gold
	TalentEngine.rebuild(state)
	page.refresh()
	await _frames(1)


## 有东西没选完时：对手那一行能点，打开选对手的那一层只能看（"选这个"灰着，下面写 note）
func _check_view_only(note: String) -> void:
	if page.battle.foe_row.disabled:
		_fail("有东西没选完时对手那一行也应能点")
	page.battle.foe_row.pressed.emit()
	await _frames(1)
	var layers := page.find_children("*", "PickLayer", true, false)
	if layers.size() != 1:
		_fail("点对手那一行应打开选对手的那一层")
		return
	for i in run.foes.size():
		var wait: Label = layers[0].find_child("Wait%d" % i, true, false)
		if not layers[0].find_child("Pick%d" % i, true, false).disabled or wait == null or wait.text != tr(note):
			_fail("有东西没选完时选对手的那一层只能看：“选这个”灰着、下面写“%s”" % tr(note))
	layers[0].close()
	await _frames(1)


## 选天赋的弹窗（开着时），没开是 null
func _talent_layer() -> TalentLayer:
	return page.flow.talent_layer if page.flow.talent_open() else null


## 第 3 回合是天赋的回合（docs/design/ui.md 6.9）：进入回合时自动打开选天赋的弹窗，3 个位置，每个位置一张天赋卡（徽章、
## TalentDB.desc 的说明），盖着的露出背面；"收起"在主按钮的位置，收起之后主按钮是"选择天赋"。弹窗上的齿轮打开菜单，
## 保存并退出、继续：弹窗又自动打开。删掉第 1 个位置的：那张烧散，露出下面那张（移上来、翻开、白光褪掉）；再删就空了；
## 删到一共只剩 1 张时没有叉。点压暗的空白处收起，买一张牌，点主按钮再打开，点一张就是选它
func _check_talent() -> void:
	await _frames(2)
	var layer := _talent_layer()
	if layer == null or state.talent_offer().is_empty() or layer.slots.size() != RunState.TALENT_SLOTS:
		_fail("第 3 回合进入时应自动打开选天赋的弹窗")
		return
	if layer.fold_button.get_global_rect() != page.battle.start_button.get_global_rect():
		_fail("“收起”应在主按钮的位置：%s，主按钮 %s" % [layer.fold_button.get_global_rect(), page.battle.start_button.get_global_rect()])
	layer.fold_button.pressed.emit()
	await _frames(1)
	if _talent_layer() or page.battle.start_button.text != "ui.adventure.choose_talent" or page.battle.start_button.disabled:
		_fail("点“收起”应关掉弹窗，主按钮是“选择天赋”、能点")
	await _check_view_only("ui.adventure.talent_first")
	page._on_start_pressed()
	await _frames(2)
	layer = _talent_layer()
	if layer == null:
		_fail("点主按钮“选择天赋”应再打开弹窗")
		return
	# 弹窗上的齿轮：打开菜单，保存并退出，继续回来弹窗又自动打开
	var offer := state.talent_offer().duplicate(true)
	layer.get_node("Gear").pressed.emit()
	await _frames(1)
	var menu := Modal.top(runner)
	if not menu is GameMenu:
		_fail("弹窗上的齿轮应打开菜单（盖在弹窗上面）")
		return
	menu.find_child("SaveQuit", true, false).pressed.emit()
	await _frames(2)
	var box: SoloSelect = _solo_box(manager)
	if box == null or box.find_child("Continue", true, false) == null:
		_fail("保存并退出之后，单人模式的选择框里冒险应能继续")
		return
	box.find_child("Continue", true, false).pressed.emit()
	await _frames(4)
	run = AdventureRun.current
	page = manager.current_scene
	layer = _talent_layer()
	if layer == null or state.talent_offer() != offer:
		_fail("读档回来天赋还没选，弹窗应自动打开、摆的和退出前一样")
		return
	_set_foes()
	var first: String = state.talent_offer().slots[0][0]
	var under: String = state.talent_offer().slots[0][1] if state.talent_offer().slots[0].size() > 1 else ""
	var card: TalentCard = layer.slots[0].card
	if card.talent != first or not TalentDB.desc(first) in card.find_children("*", "Label", true, false).map(func(l): return l.text):
		_fail("天赋卡应写 TalentDB.desc 的说明")
	if under and (not layer.slots[0].has("under") or layer.slots[0].under.talent != ""):
		_fail("盖着的那张应露出背面")
	if not card.size.is_equal_approx(FoldLayer.card_size(layer.size, SafeArea.margins(layer.get_viewport()), global_var.touch)):
		_fail("天赋卡应是 FoldLayer.card_size 的大小，实际 %s" % card.size)
	layer.find_child("Discard0", true, false).pressed.emit()
	await _frames(1)
	if state.talent_offer().slots[0].has(first) or (under and layer.slots[0].card.talent != under):
		_fail("删掉之后应露出下面那张")
	var burning := layer.find_children("*", "CanvasGroup", false, false)
	if burning.size() != 1 or burning[0].get_child(0).talent != first:
		_fail("删掉的那张应烧散")
	await runner.create_timer(TalentLayer.BURN + TalentLayer.RISE_DELAY + TalentLayer.RISE + 2 * TalentLayer.FLIP + TalentLayer.SHINE + 0.1).timeout
	if layer.find_children("*", "CanvasGroup", false, false) or (under and (not layer.slots[0].card.visible or layer.slots[0].card.scale != Vector2.ONE
			or layer.slots[0].card.glow != 0.0 or layer.slots[0].flip.visible)):
		_fail("删除的动画播完：烧散的去掉，露出来的那张翻开、白光褪掉")
	# 再删第 1 个位置就空了；删到一共只剩 1 张时没有叉
	for i in [0, 1, 1, 2]:
		if state.can_discard_talent(i) == "":
			layer.find_child("Discard%d" % i, true, false).pressed.emit()
			await _frames(1)
	if layer.slots[0].has("card") or layer.find_children("Discard*", "", true, false):
		_fail("删空的位置应是空的，一共只剩 1 张时不应有叉")
	# 点压暗的空白处收起；收起后商店照常，买一张牌
	var click := _left(false)
	click.position = Vector2(layer.size.x / 2, layer.size.y - 30)
	layer._gui_input(click)
	await _frames(1)
	if _talent_layer():
		_fail("点压暗的空白处应收起弹窗")
	state.gold += 10
	# 买一张不会凑够三张的（合成了张数就不是 +1）
	var slot: int = range(state.shop.size()).filter(func(i): return state.shop[i] != "" and state.owned(state.shop[i]) < 2)[0]
	var bought: String = state.shop[slot]
	var count := state.hand.size() + state.lineup().size()
	if not page.apply(state.buy(slot)) or state.hand.size() + state.lineup().size() != count + 1 or not page.board.show_shop:
		_fail("天赋没选时商店照常能买（%s）" % bought)
	page._on_start_pressed()
	await _frames(2)
	layer = _talent_layer()
	if layer == null:
		_fail("收起后点主按钮应再打开弹窗")
		return
	# 点一张就是选它：逻辑立刻生效，主按钮是"选对手"；那张飞到牌子上的座（徽章对准座），播完弹窗去掉、牌子上是徽章、天赋给的牌进手牌
	var chosen: String = state.talent_offer().slots[2][0]
	var flying: TalentCard = layer.find_child("Talent2", true, false)
	var seat: Rect2 = page.plaque.seat_rect(1)
	flying.pressed.emit()
	await _frames(1)
	if state.talents.is_empty() or state.talents[0].id != chosen or page.battle.start_button.text != "ui.adventure.pick":
		_fail("点一张明的天赋就是选它，主按钮跟着变成“选对手”")
	layer.close()
	if not page.flow.talent_open():
		_fail("选中的动画在播时不应收起")
	layer._tween.pause()
	layer._tween.custom_step(TalentLayer.CHOSEN - 0.0001)
	var badge := flying.badge_rect()
	var landed := Rect2(flying.global_position + badge.position * flying.scale, badge.size * flying.scale)
	if landed.get_center().distance_to(seat.get_center()) > 1 or absf(landed.size.y - seat.size.y) > 1:
		_fail("选中的那张，徽章应落在牌子上的座：%s，座 %s" % [landed, seat])
	layer._tween.custom_step(0.01)
	await _frames(1)
	if page.flow.talent_open() or page.plaque._seats[0][1] != chosen:
		_fail("选中的动画播完：弹窗去掉，牌子上第 1 个座是徽章")
	if page.board.hand_node.player_hand.size() != state.hand.size():
		_fail("播完按发生了什么重新摆：手牌 %d 张，状态里 %d 张" % [page.board.hand_node.player_hand.size(), state.hand.size()])
	# 天赋给的"几张里选 1 张"在商店的位置
	while state.card_offer():
		page.choose_pending(0)
		await _frames(1)
	if state.waiting():
		_fail("选完天赋之后待选的应都处理完")
	# 天赋给的"几张里选 1 张"一次拿 2 张：面板上写"获得 2 张"，选了进手牌 2 张（用手里没有的牌，不合成）
	var cards := _unowned(3)
	for c in cards:
		state.pool.take(c)
	state.pending_cards.append({"kind": "pick", "source": "t123", "cards": cards, "gain": 2})
	page.refresh()
	await _frames(1)
	if page.pending_panel.gain() != 2:
		_fail("天赋给的一次拿 2 张时面板上应写“获得 2 张”")
	var held := state.hand.size()
	page.choose_pending(2)
	await _frames(1)
	if page.pending_panel.gain() != 0 or state.hand.size() != held + 2:
		_fail("选了应进手牌 2 张，实际 %d → %d" % [held, state.hand.size()])


## 快速升级：细看面板里是"使用"（能不能按问 RunState.can_use）、"卖出 +0"；拖出手牌那一排松手就用掉，升 1 级
func _check_level_item() -> void:
	var board: BuildBoard = page.board
	var card = board.hand_node.player_hand.filter(func(c): return c.card_id == "level_up")
	if card.is_empty():
		_fail("快速升级应在手牌里")
		return
	var level := state.level
	# 天赋（t051）也可能给一张，按张数算
	var count := state.hand.filter(func(item): return item.card == "level_up").size()
	var buttons := _detail(card[0])
	if buttons.keys() != ["ui.item.use", tr("ui.shop.sell_action") % 0] or buttons["ui.item.use"].disabled != (state.can_use(board.place_of(card[0])[1]) != ""):
		_fail("快速升级的细看面板应是“使用”“卖出 +0”，使用能不能按问 RunState.can_use")
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.close()
	await _frames(1)
	if state.can_use(board.place_of(card[0])[1]) != "":
		return
	board.start_drag(card[0])
	board.drag_to(board.slots[0].global_position)
	board.finish_drag()
	await _frames(1)
	if state.level != level + 1 or state.hand.filter(func(item): return item.card == "level_up").size() != count - 1:
		_fail("用了快速升级应升 1 级，实际 %d → %d" % [level, state.level])


## 摆出两个事件（docs/design/ui.md 6.9）：事件的弹窗自动打开，两张事件卡；收起之后主按钮是"处理事件"、指南针亮，
## 选对手的那一层只能看（"先处理事件"）；指南针再打开。复制：选了之后是"选择目标"，点了收起弹窗、进入点选目标，点场上第 1 格就复制、
## 事件办完（主按钮回到"选对手"、指南针灰）。魔鬼交易：点了先确认（红色的确定），成交之后生命和上限各少 1。特训：选了之后"放弃"
## 要确认，放弃了记成 skip。精英的回合：对手那一行是"精英"的牌子和精英的图标，选对手的那一层只有一排。调试控制台的"指定下一个事件"
func _check_event() -> void:
	var offer := func(pair: Array) -> void:
		page.refresh(state.offer_events(pair).events)
		await _frames(2)
	await offer.call(["copy", "devil"])
	var layer: EventLayer = page.flow.event_layer if page.flow.event_open() else null
	if layer == null or layer.cards.size() != 2 or layer.cards.map(func(c): return c.event) != ["copy", "devil"]:
		_fail("摆出事件时应自动打开事件的弹窗，两张事件卡")
		return
	layer.fold_button.pressed.emit()
	await _frames(1)
	if page.flow.event_open() or page.battle.start_button.text != "ui.event.handle" or page.battle.start_button.disabled or page.battle.event_button.disabled:
		_fail("收起之后主按钮应是“处理事件”（能按），指南针亮")
	await _check_view_only("ui.adventure.event_first")
	page.battle.event_button.pressed.emit()
	await _frames(1)
	if not page.flow.event_open():
		_fail("点指南针应再打开事件的弹窗")
		return
	page.flow.event_layer.chose.emit(0)
	await _frames(1)
	layer = page.flow.event_layer
	if layer.cards.size() != 1 or layer.options.size() != 1 or layer.options[0].text != "ui.event.pick_target" or layer.end_button.text != "ui.event.skip":
		_fail("选了复制：一张卡、一个“选择目标”、右上角“放弃”")
		return
	state.debug_gold(20)
	# 场上第 1 格摆一张手里、场上都没有的角色（选的天赋可能把场上卖光；复制的那张不会凑够三张合成）
	_field(_unowned(1))
	var copied: String = state.lineup_slots[0].card
	var hand := state.hand.size()
	layer.stepped.emit(0)
	await _frames(1)
	if page.flow.event_open() or page.board.picker == null:
		_fail("点“选择目标”应收起弹窗、进入点选目标")
		return
	page.board.pick_at(page.board.slots[0].global_position)
	await _frames(2)
	if state.hand.size() != hand + 1 or state.hand[-1].card != CardDB.base_id(copied) or state.event_offer() or page.battle.start_button.text != "ui.adventure.pick" \
			or not page.battle.event_button.disabled:
		_fail("点场上第 1 格应复制它、事件办完：主按钮回到“选对手”、指南针灰")
	await offer.call(["supply", "devil"])
	var life := state.life
	page.flow.event_layer.chose.emit(1)
	await _frames(2)
	var dialogs := page.find_children("*", "Dialog", true, false)
	if dialogs.size() != 1:
		_fail("选魔鬼交易应先确认一次")
		return
	dialogs[0].find_children("*", "UiButton", true, false)[-1].pressed.emit()
	await _frames(2)
	if state.life != life - 1 or state.max_life != run.life_cap() - 1 or page.flow.event_open():
		_fail("魔鬼交易成交：生命和上限各少 1，弹窗关掉；实际 %d/%d" % [state.life, state.max_life])
	await offer.call(["training", "change"])
	page.flow.event_layer.chose.emit(0)
	await _frames(1)
	page.flow.event_layer.finished.emit()
	await _frames(2)
	dialogs = page.find_children("*", "Dialog", true, false)
	if dialogs.size() != 1:
		_fail("放弃事件应确认一次")
		return
	dialogs[0].find_children("*", "UiButton", true, false)[-1].pressed.emit()
	await _frames(2)
	if state.event_offer() or state.event_log[-1].end != "skip":
		_fail("放弃了：事件没了，记成 skip")
	# 精英的回合（这里直接换对手）：对手那一行是"精英"的牌子、"胜"和精英的图标；选对手的那一层只有一排
	var foes := run.foes.duplicate(true)
	run.foes = [STRONG.duplicate()]
	run.foes[0].merge({"tier": "elite", "pack": "", "gold": 0, "elite": "elite"}, true)
	page.refresh()
	var labels: Array = page.battle.foe_row.find_children("*", "Label", true, false).map(func(l): return l.text)
	if page.battle.foe_row.get_child_count() != 2 or not "ui.adventure.tier_elite" in labels \
			or page.battle.foe_row.get_child(1).find_child("WinMark", false, false) == null:
		_fail("精英的回合：对手那一行应是“精英”的牌子、“胜”和精英的图标，实际 %s" % [labels])
	page.battle.foe_row.pressed.emit()
	await _frames(1)
	var layers := page.find_children("*", "PickLayer", true, false)
	if layers.size() != 1 or layers[0].find_child("Pick1", true, false) != null or layers[0].find_child("Pick0", true, false) == null:
		_fail("精英的回合：选对手的那一层只有一排")
	for opened in layers:
		opened.close()
	run.foes = foes
	page.refresh()
	var chooser: ItemChooser = page.open_console().open_events()
	await _frames(1)
	chooser.find_child("smelt", true, false).pressed.emit()
	await _frames(1)
	if state.next_event != "smelt" or page.find_children("*", "ItemChooser", true, false).any(func(c): return not c.is_queued_for_deletion()):
		_fail("指定下一个事件：点了熔炼，下一个事件的回合会摆出它，面板关掉")
	state.next_event = ""


## 选了对手（存档点）之后保存并退出：回主菜单、存档留着；再点"冒险"弹入口的对话框，继续：和退出前一样
func _check_save_quit() -> void:
	_set_foes()
	await _pick(1)
	var before := [state.turn, state.life, state.gold, run.picked, state.hand.map(func(item): return item.card), run.results.duplicate()]
	var menu: GameMenu = page.open_menu()
	menu.find_child("SaveQuit", true, false).pressed.emit()
	await _frames(2)
	if AdventureRun.current != null or manager.current_scene != null or RunSave.check() != "":
		_fail("保存并退出应回主菜单、存档留着")
		return
	var box: SoloSelect = _solo_box(manager)
	var start: Control = box.find_child("Continue", true, false) if box else null
	if start == null or box.find_child("NewRun", true, false) == null:
		_fail("有存着的一局时，单人模式的选择框里冒险应有“继续”“新的一局”")
		return
	if _badges(box) != run.talent_seats():
		_fail("选择框里应画出天赋（徽章和没到的座）：%s" % [_badges(box)])
	# 金色的按钮在同一个位置：和没有存着的一局时的"开始"一样
	var fresh := SoloSelect.new()
	fresh.reason = "none"
	fresh._build()
	manager.add_child(fresh)
	await _frames(1)
	var same_spot: bool = fresh.find_child("Start", true, false).get_global_rect().is_equal_approx(start.get_global_rect())
	var same_size: bool = fresh.find_child("Adventure", true, false).size.is_equal_approx(box.find_child("Adventure", true, false).size)
	fresh.free()
	if not same_spot or not same_size:
		_fail("冒险那一块大小不变、金色的按钮在同一个位置（开始 / 继续）")
	start.pressed.emit()
	await _frames(3)
	run = AdventureRun.current
	page = manager.current_scene
	var after := [state.turn, state.life, state.gold, run.picked, state.hand.map(func(item): return item.card), run.results]
	if run == null or after != before or page.battle.start_button.text != "ui.battle.start":
		_fail("继续应和退出前一样：%s，实际 %s" % [before, after])


## 只剩 1 点生命时输了："结束这一局"（确认一次）→ 出局的结算页，存档删掉
func _check_out() -> void:
	_field(["soldier"])
	state.life = 1
	var winner := await _battle("End")
	await _frames(2)
	var summary = manager.current_scene
	if winner != 1 or not summary is RunSummary or summary.info.end != "out" or RunSave.exists() or AdventureRun.current != null:
		_fail("只剩 1 点生命时输了点结束这一局，应进出局的结算页、存档删掉")
		return
	if _badges(summary) != summary.info.seats + summary.info.extras or summary.info.seats[0] == "":
		_fail("结算页的天赋应是选了的天赋的徽章，后面是额外的天赋：%s" % [_badges(summary)])
	# 结算页的"对局记录"：进这一局的记录（刚写成的那个文件），返回回到结算页
	var record_button: Button = summary.find_child("Record", true, false)
	if record_button == null or summary.record_path == "" or summary.record_path != RunRecord.last_path:
		_fail("结算页应有“对局记录”，指向刚打完的这一局的文件")
		return
	record_button.pressed.emit()
	await _frames(2)
	var record_page = manager.current_scene
	if not record_page is RecordPage or record_page.path != RunRecord.last_path or record_page.info.end != "out":
		_fail("结算页的“对局记录”应进这一局的页面")
		return
	record_page.find_child("Back", true, false).pressed.emit()
	await _frames(2)
	if not manager.current_scene is RunSummary or manager.current_scene.info.end != "out":
		_fail("这一局的页面的返回应回到结算页")


## 加成的标签（docs/design/art-direction.md 3.3）：场上的二郎神带着战斗力 +5、装备带着基础技能 +1：卡面的战斗力是加过的、紫色（和印的不一样）；
## 细看面板里有"加成"一栏（角色的、"装备 xx"下面装备的（只有装备带标签时也在"装备 xx"下面，单独的装备不写），加在二郎神没有的腐蚀上的标着"没生效"，附加的庇护点一下展开"附加"的说明）；选对手、开战，战斗页面上的牌带着标签，开战时的战斗力是加过的
func _check_bonus() -> void:
	var unit: Dictionary = state.lineup_slots[0]
	var plus := {"kind": "strength", "amount": 5, "source": "t001"}
	var gear := {"kind": "skills", "amount": 1, "source": "t002"}
	var dead := {"kind": "skills", "skill": "corrode", "amount": 2, "source": "t003"}
	var shelter := {"kind": "keyword", "keyword": "shelter", "amount": 1, "source": "t004"}
	# 只有装备带标签：角色的细看面板里也在"装备 xx"下面；单独的装备（手牌里）不写"装备 xx"
	unit.equip = RunState.new_item("lionheart")
	unit.equip.tags = [gear]
	var loose := RunState.new_item("lionheart")
	loose.tags = [gear]
	state.hand.append(loose)
	page.refresh()
	var caption := tr("ui.detail.bonus_equip") % CardDB.card_name("lionheart")
	for check in [[[RunState.LINEUP, 0], true, "只有装备带标签的角色"], [[RunState.HAND, state.hand.size() - 1], false, "单独的装备"]]:
		_detail(page.board.card_at(check[0]))
		var opened := page.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
		var shown: Array = opened[0].find_children("*", "Label", true, false).map(func(l): return l.text) if opened else []
		if not CardTags.text(gear) in shown or (caption in shown) != check[1]:
			_fail("%s的细看面板：“加成”里%s“%s”" % [check[2], "应有" if check[1] else "不应有", caption])
		for detail in opened:
			detail.free()
	state.hand.pop_back()
	unit.tags = [plus, dead, shelter]
	page.refresh()
	var card = page.board.card_at([RunState.LINEUP, 0])
	var expected := CardDB.combine("erlang", "lionheart", [plus, dead, shelter], [gear])
	if card.tags != {"card": [plus, dead, shelter], "equip": [gear]} or card.face.strength_label() != [str(expected.strength), CardFace.CHANGED_SPECIAL]:
		_fail("带标签的牌：卡面的战斗力应是加过的 %d、紫色，实际 %s" % [expected.strength, card.face.strength_label()])
	_detail(card)
	var details := page.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
	var texts: Array = details[0].find_children("*", "Label", true, false).map(func(l): return l.text) if details else []
	var want := [tr("ui.detail.bonus"), CardTags.text(plus), tr("ui.detail.bonus_equip") % CardDB.card_name("lionheart"), CardTags.text(gear)]
	if not want.all(func(t): return t in texts):
		_fail("细看面板应有“加成”一栏：%s" % [want])
	var inactive: Array = details[0].find_children("Inactive", "Label", true, false) if details else []
	if inactive.size() != 1 or not tr("ui.detail.bonus_inactive") in inactive[0].text:
		_fail("没生效的加成（二郎神没有腐蚀）应标着“没生效”")
	var attach: Array = details[0].find_children("Attach", "Button", true, false) if details else []
	var note: Array = details[0].find_children("AttachDesc", "Label", true, false) if details else []
	if attach.size() != 1 or note.size() != 1 or note[0].visible or attach[0].text != CardTags.text(shelter):
		_fail("附加的庇护应是能点的一行，说明先收着")
	else:
		attach[0].pressed.emit()
		if not note[0].visible or not tr("keyword_desc.attach") in note[0].text:
			_fail("点附加的那一行应展开“附加”的说明")
	for detail in details:
		detail.free()
	if run.picked < 0:
		await _pick(0)
	page._on_start_pressed()
	await _frames(2)
	var battle_manager: Node = manager.get_node_or_null("main/battle_manager")
	var fighter = battle_manager._cards.get("2-0") if battle_manager else null
	if fighter == null or fighter.tags != {"card": [plus, dead, shelter], "equip": [gear]} or fighter.face.live.strength != expected.strength:
		_fail("战斗页面上的牌应带着标签，开战时的战斗力是加过的 %d" % expected.strength)


## 结算页"再来一局"：新的一局；跳到最后一个回合（首领，_check_boss）赢了 → 通关的结算页（钻石那一行：是 0 的项不画，合计加进进度存档）；
## "主菜单"回主菜单
func _check_clear() -> void:
	var summary = manager.current_scene
	if not summary is RunSummary:
		return
	var gems := SaveData.diamonds()
	var first_clear := not SkinDB.owns("phoenix.ink")
	seed(SEED)
	summary.find_child("Again", true, false).pressed.emit()
	await _frames(1)
	await _choose_difficulty(manager)
	run = AdventureRun.current
	page = manager.current_scene
	if run == null or state.turn != 1 or not page.has_method("apply"):
		_fail("再来一局应开始新的一局")
		return
	state.turn = run.rounds() - 1
	run._start_round()
	state.pending_talents.clear()
	await _check_boss()
	run.foes[0].code = WEAK.code
	run._save()
	_field(["erlang"])
	await _check_bonus()
	await _finish_battle(manager, "Continue")
	await _frames(2)
	summary = manager.current_scene
	if not summary is RunSummary or summary.info.end != "clear" or summary.info.turn != run.rounds():
		_fail("打赢最后一个回合应进通关的结算页")
		return
	# 钻石：跳到最后一个回合打赢首领，强对手 1 个、通关 3 个（简单），没有进度的
	var row: Node = summary.find_child("Diamonds", true, false)
	var parts: Array = ["progress", "strong", "clear"].filter(func(k): return row and row.find_child("Diamond_" + k, true, false) != null)
	var total: Label = row.find_child("DiamondTotal", true, false).find_child("Amount", true, false) if row else null
	var got := [summary.info.diamonds, parts, total.text if total else "", SaveData.diamonds() - gems]
	if got != [{"progress": 0, "strong": 1, "clear": 3}, ["strong", "clear"], "+4", 4]:
		_fail("通关的结算页：钻石应是首领 1 个、通关 3 个、只画这两项、合计 +4、加进进度存档，实际 %s" % [got])
	# 第一次通关简单：发九天玄凤-国风墨韵（不自动换上），结算页先弹获得皮肤的提示；关掉接着看结算页
	var gains: Array = summary.find_children("*", "SkinGain", true, false)
	var expected: Array = ["phoenix.ink"] if first_clear else []
	if summary.new_skins != expected or gains.size() != expected.size() or not SkinDB.owns("phoenix.ink") or SkinDB.using("phoenix") != "":
		_fail("通关简单：第一次应发九天玄凤-国风墨韵、弹一次提示、不自动换上，实际 %s" % [summary.new_skins])
	for gain in gains:
		gain.close()
	await _frames(1)
	# 最后的阵容的头像：点一下是细看，带着加成的标签（二郎神战斗力 +5）
	var units: Array = _units_in(summary)
	var detail: CardDetail = _tap_unit(units[0], summary) if units else null
	if units.size() != summary.info.lineup.size() or not _unit_detail_ok(detail, summary.info.lineup[0]) or detail.tags.card.is_empty():
		_fail("结算页的头像：点一下应打开这个单位的细看，带着加成的标签")
	if detail:
		detail.free()
	summary.find_child("LineupCode", true, false).pressed.emit()
	await _frames(1)
	var panels: Array = summary.find_children("*", "LineupCodePanel", true, false)
	if panels.size() != 1 or panels[0]._notes.text != tr("ui.lineup_code.no_bonus"):
		_fail("阵容里有带加成的牌时，结算页的阵容码下面应提示“阵容码不含加成”")
	for panel in panels:
		panel.free()
	summary.find_child("MainMenu", true, false).pressed.emit()
	await _frames(2)
	if manager.current_scene != null or not manager.has_node("MenuScene"):
		_fail("结算页的主菜单应回主菜单")
