extends "res://tests/page_harness.gd"
## 手机上的安全区和点击范围（按样稿的数模拟安全区，页面画在 2376 × 1080 的视口里）：科研模式、闯关布阵的齿轮、按钮、卡位、手牌、选卡区都在安全区里面；
## 右列按钮、选卡区顶栏的点击范围不小于 110、相邻的不重叠，勾选块排在顶栏里（屏幕窄时收进"筛选"按钮和面板，觉醒、我方 / 对方留在顶栏）；
## 右列不压住齿轮和选卡区（安全区上下多留一些也是）；冒险模式的备战页面和新加的各层、调试工具同样查。
## 松手的范围铺到屏幕边：冒险的备战页面松在安全区外面的右下角是卖出、松在手牌下面的边上是放回手牌；闯关布阵的手牌那一排同样到下边。
## 设置页面（开发版多一组）放不下时那一列上下滚动，在安全区里面，滚到底看得到版本号。
## 主菜单右上角更新公告的按钮、更新公告的面板（叉、目录里的每一项、右边的内容）。
## 由 smoke_tests.gd 的冒烟流程最后调用。


func _init(test_runner) -> void:
	super(test_runner, "[smoke-safe] ")


func run_all() -> void:
	var touch := global_var.touch
	global_var.touch = true
	SafeArea.simulated = SafeArea.MOCKUP
	var view := SubViewport.new()
	view.size = Vector2i(2376, 1080)
	runner.root.add_child(view)
	var sandbox: Control = load("res://scenes/sandbox/sandbox.tscn").instantiate()
	view.add_child(sandbox)
	await _frames(2)
	var safe := SafeArea.rect(view)
	var picker: CardPicker = sandbox.get_node("Picker")
	_inside("科研模式的齿轮", _hit(sandbox.get_node("Gear")), safe)
	# 右列：手机上交换双方、清空全部并排；点击范围不伸进选卡区，也不压住齿轮。安全区上下再多留一些（真机的状态栏、手势条）也要放得下
	for margins in [SafeArea.MOCKUP, {"left": 132.0, "top": 0.0, "right": 132.0, "bottom": 110.0}]:
		SafeArea.simulated = margins
		sandbox._layout()
		await _frames(1)
		var room := SafeArea.rect(view)
		var buttons: Array = sandbox.get_node("RightColumn").find_children("*", "UiButton", true, false)
		_check_hits("科研模式的右列", buttons)
		var lowest := 0.0
		for button in buttons:
			_inside("科研模式的 " + button.name, _hit(button), room)
			lowest = maxf(lowest, _hit(button).end.y)
		var column: Rect2 = sandbox.get_node("RightColumn").get_global_rect()
		if column.position.y < sandbox.get_node("Gear").get_global_rect().end.y or lowest > picker.position.y:
			_fail("科研模式的右列应在齿轮下面、点击范围在选卡区上面，实际 %s，最下面的点击范围到 %d，选卡区从 %d 开始" % [column, lowest, picker.position.y])
		_inside("选卡区", picker.get_global_rect(), room)
		for slot in sandbox._slots[1] + sandbox._slots[2]:
			_inside("科研模式的卡位", Rect2(slot.global_position - slot.size / 2, slot.size), room)
	# 选卡区的顶栏：标签页、星级和种族的勾选块、搜索框、觉醒、我方 / 对方的切换排在一行放得下（不左右拖动，没有"筛选"按钮），
	# 点击范围都在顶栏里、不小于 110、不重叠；搜索框不窄于 PHONE_SEARCH_MIN
	SafeArea.simulated = SafeArea.MOCKUP
	sandbox._layout()
	await _frames(1)
	var search_box: LineEdit = picker.find_children("*", "LineEdit", true, false)[0]
	var tabs := picker.find_children("*", "TabButton", true, false)
	if not picker.inline_filters or picker.filter_button.is_visible_in_tree() or search_box.size.x < CardPicker.PHONE_SEARCH_MIN - 0.5:
		_fail("手机宽度下勾选块应排在顶栏里，搜索框至少 %d 宽，实际 %d" % [CardPicker.PHONE_SEARCH_MIN, search_box.size.x])
	var head: Array = tabs + picker._stars.values() + picker._races.values() + [search_box, picker.awakened_toggle, picker.side_toggle]
	_check_hits("选卡区的顶栏", head)
	var cards_top: float = picker._scroll.get_global_rect().position.y
	for control in head:
		var r: Rect2 = _hit(control)
		_inside("选卡区顶栏的 " + control.get_class(), r, safe)
		if r.position.y < picker.position.y or r.end.y > cards_top + 0.5 or r.end.x > picker.get_global_rect().end.x:
			_fail("选卡区顶栏的点击范围应在顶栏里，实际 %s" % r)
			break
	# 屏幕窄（这里把安全区左右放宽到 330）：勾选块收进"筛选"按钮，点开是筛选面板（盖在页面上的一层）；
	# 勾选块点击范围不小于 110、不重叠；点了立刻生效，筛选按钮变金框；关掉后勾选块放回去；屏幕宽回来又排回顶栏
	SafeArea.simulated = {"left": 330.0, "top": 0.0, "right": 330.0, "bottom": 50.0}
	sandbox._layout()
	await _frames(1)
	if picker.inline_filters or not picker.filter_button.is_visible_in_tree():
		_fail("顶栏放不下时勾选块应收进“筛选”按钮")
	_check_hits("选卡区的顶栏（收起勾选块）", tabs + [picker.filter_button, search_box, picker.awakened_toggle, picker.side_toggle])
	var panel: Modal = picker.open_filters()
	await _frames(2)
	if Modal.top(runner) != panel:
		_fail("筛选面板应是盖在页面上的一层")
	var chips: Array = picker._stars.values() + picker._races.values()
	_check_hits("筛选面板的勾选块", chips)
	for chip in chips:
		_inside("筛选面板的勾选块", _hit(chip), safe)
	picker._races["beast"].pressed.emit()
	if picker.races != ["beast"] or not picker.filter_button.button_pressed:
		_fail("筛选面板里点种族应立刻生效，筛选按钮变金框")
	panel.close()
	await _frames(1)
	if picker._star_row.get_parent() != picker._filter_home or picker._race_row.get_parent() != picker._filter_home:
		_fail("关掉筛选面板后勾选块应放回选卡区")
	picker._toggle_race("beast")
	if picker.filter_button.button_pressed:
		_fail("没有筛选条件时筛选按钮不应是金框")
	SafeArea.simulated = SafeArea.MOCKUP
	sandbox._layout()
	await _frames(1)
	if not picker.inline_filters or picker._star_row.get_parent() == picker._filter_home:
		_fail("屏幕宽回来，勾选块应排回顶栏")
	sandbox.free()

	var setup: Control = load("res://scenes/level/level_setup.tscn").instantiate()
	setup.level_id = LevelDB.all().keys()[0]
	view.add_child(setup)
	await _frames(2)
	_inside("闯关布阵的齿轮", _hit(setup.get_node("Gear")), safe)
	# 教学关：关卡名左边再看开场文字的按钮，和齿轮的点击范围不重叠
	var intro: Control = setup.get_node("Title/NameRow/Intro")
	_inside("闯关布阵的开场文字的按钮", _hit(intro), safe)
	_check_hits("闯关布阵的齿轮和开场文字的按钮", [setup.get_node("Gear"), intro])
	var buttons: Array = setup.get_node("RightColumn").find_children("*", "UiButton", true, false)
	_check_hits("闯关布阵的右列", buttons)
	for button in buttons:
		_inside("闯关布阵的 " + button.name, _hit(button), safe)
	for slot in setup.get_node("player_card_slots").get_children():
		_inside("闯关布阵的卡位", Rect2(slot.global_position - slot.size / 2, slot.size), safe)
	_inside("手牌那一排", setup.get_node("player_hand").row_rect().grow_individual(0, -12, 0, -12), safe)
	# 手牌那一排松手的范围往下到屏幕边：拖场上的牌，指针在手牌下面的边上（安全区外面）是放回手牌
	var level_cards: BoardDrag = setup.get_node("advanced_card_manager")
	var level_hand: Node = setup.get_node("player_hand")
	level_cards.place_card(level_hand.player_hand[0], setup.get_node("player_card_slots").get_child(0))
	level_cards.start_drag(setup.get_node("player_card_slots").get_child(0).card_in_slot)
	level_cards.drag_to(Vector2(level_hand.row_rect().get_center().x, view.size.y - 4))
	if level_cards.layer == null or level_cards.layer.hot.get("target") != "hand":
		_fail("闯关布阵：指针在手牌下面的边上（安全区外面）应是放回手牌")
	level_cards.cancel_drag()
	setup.free()

	# 设置页面：开发版多一组，手机上这一列放不下，上下滚动；滚动区域在安全区里面，滚到底看得到最下面的版本号
	var settings: Control = load("res://scenes/settings/settings.tscn").instantiate()
	view.add_child(settings)
	await _frames(3)
	var scroll: ScrollContainer = settings.get_node("Scroll")
	_inside("设置的那一列", scroll.get_global_rect(), safe)
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await _frames(2)
	if not scroll.get_global_rect().grow(0.5).encloses(settings.find_child("Version", true, false).get_global_rect()):
		_fail("设置：滚到底应看得到最下面的版本号")
	settings.free()

	# 冒险模式的备战页面：齿轮、经济区的按钮、战斗区的按钮点击范围不小于 110、不重叠，都在安全区里面；
	# 商店的牌、卡位、手牌那一排、卖出的判定范围、左下角的牌子也在里面（卖出的底色铺到屏幕边）
	# （开发模式开着：齿轮、收起下面的"调试"也算进去）
	AdventureRun.start(3, "easy", false)
	var dev_mode := GameSettings.dev_mode
	GameSettings.dev_mode = true
	var build: Control = load("res://scenes/adventure/build.tscn").instantiate()
	view.add_child(build)
	await _frames(2)
	var econ: EconPanel = build.econ
	var econ_buttons: Array = [build.get_node("Gear"), build.fold_button, build.debug_button, econ.level_block, econ.upgrade, econ.refresh_button,
		econ.lock_button]
	_check_hits("备战页面的齿轮和经济区", econ_buttons)
	var battle_buttons: Array = build.battle.find_children("*", "HitButton", true, false) + [build.battle.start_button]
	_check_hits("备战页面的战斗区", battle_buttons)
	for control in econ_buttons + battle_buttons:
		_inside("备战页面的 " + control.name, _hit(control), safe)
	for card in build.board.shop_cards:
		var face_size: Vector2 = card.face.get_size()
		_inside("商店的牌", Rect2(card.global_position - face_size / 2, face_size + Vector2(0, ShopOffer.INFO_GAP + ShopOffer.INFO_H)), safe)
	for slot in build.slots:
		_inside("备战页面的卡位", Rect2(slot.global_position - slot.size / 2, slot.size), safe)
	_inside("备战页面的手牌那一排", build.hand.row_rect().grow_individual(0, -12, 0, -12), safe)
	_inside("卖出的判定范围", build.board.sell_rect, safe)
	_inside("左下角的牌子", _hit(build.plaque), safe)
	# 对手那一行（没选、选了弱的、选了强的（带金币））：点击范围不小于 110 宽、100 高（夹在卡位和图标按钮之间，扩到碰上为止），
	# 在安全区里，不碰战斗区的按钮和卡位
	for picked in [-1, 0, 1]:
		build.run.picked = picked
		build.refresh()
		await _frames(2)
		var row: FoeRow = build.battle.foe_row
		var row_hit := Rect2(row.global_position + row.hit_rect().position, row.hit_rect().size)
		if row_hit.size.x < HitButton.HIT - 0.5 or row_hit.size.y < 100:
			_fail("对手那一行的点击范围应不小于 110 宽、100 高，实际 %s" % [row_hit.size])
		_inside("对手那一行", row_hit, safe)
		for control in battle_buttons:
			if row_hit.intersects(_hit(control)):
				_fail("对手那一行的点击范围不应碰到 %s" % control.name)
		for slot in build.slots:
			if row_hit.intersects(Rect2(slot.global_position - slot.size / 2, slot.size)):
				_fail("对手那一行的点击范围不应伸进卡位")
	build.run.picked = -1
	build.refresh()
	if _hit(build.plaque).intersects(build.hand.row_rect().grow_individual(0, -12, 0, -12)):
		_fail("左下角的牌子不应压住手牌那一排")
	if not build.board.sell_paint.encloses(build.board.sell_rect) or build.board.sell_paint.end.x < view.size.x - 0.5:
		_fail("卖出的底色应铺到屏幕边")
	await _check_edge_drops(build, view)
	# 收起成细栏：细栏里的简写和经济区的按钮、齿轮、收起按钮，点击范围不小于 110、不重叠，都在安全区里面；队列让开齿轮那一竖条
	GameSettings.collapsed_view = "foe"
	build.set_collapsed(true)
	await _frames(2)
	var bar_buttons: Array = build.shop_frame.minis + [econ.refresh_button, econ.lock_button, econ.level_block, econ.upgrade, build.get_node("Gear"), build.fold_button,
		build.debug_button]
	_check_hits("备战页面收起后的细栏", bar_buttons)
	for control in bar_buttons:
		_inside("细栏的 " + control.name, _hit(control), safe)
	# 手机上拖动时的大图比较高，收起时会压到手牌区和卖出那一条：指针在左半边（大图在右边）、右半边各拖一次，不报错
	build.state.gain("tiger")
	build.refresh()
	var dragged: Node = build.board.hand_node.player_hand[0]
	build.board.start_drag(dragged)
	for x in [0.1, 0.5, 0.9]:
		build.board.drag_to(Vector2(view.size.x * x, build.board.hand_zone.get_center().y))
	if build.board.layer and build.board.layer.zones.any(func(z): return z.rect.size.x < 0 or z.rect.size.y < 0):
		_fail("拖动层的区域让开大图后不应是负的宽")
	build.board.cancel_drag()
	await _check_foe_strip_safe(build, bar_buttons, safe)
	var last_slot: CardSlot = build.slots[6]
	for button in [build.fold_button, build.debug_button]:
		if _hit(button).intersects(Rect2(last_slot.global_position - last_slot.size / 2, last_slot.size).grow(-1)):
			_fail("收起后队列应让开 %s" % button.name)
	build.set_collapsed(false)
	await _check_adventure_safe(build, view, safe)
	await _check_debug_safe(build, safe)
	await _check_notes_safe(view, safe)
	GameSettings.dev_mode = dev_mode
	AdventureRun.current = null
	view.free()
	global_var.touch = touch
	SafeArea.simulated = {}


## 收起商店后的对方一排（手机）："选对手"的点击范围不小于 110、在安全区里面，不和细栏的按钮重叠、不压住头像（7 个人）；
## 没选、选了，三种设置下卡位和手牌都在安全区里面，对手那一行的点击范围不碰卡位和图标按钮
func _check_foe_strip_safe(build: Control, bar_buttons: Array, safe: Rect2) -> void:
	var strip: FoeStrip = build.foe_strip
	var foes: Array = build.run.foes
	var seven := " / ".join(range(7).map(func(_i): return "soldier+iron_sword"))
	build.run.foes = foes.map(func(foe): return foe.merged({"code": seven, "view": "order", "order": range(7)}, true))
	build.refresh()
	await _frames(1)
	if strip.groups.size() != 2:
		_fail("手机上收起商店、没选对手时应有两个框")
		return
	var hits: Array = strip.groups.map(func(g): return Rect2(g.button.global_position + g.button.hit.position, g.button.hit.size))
	for i in 2:
		_inside("收起商店后的“选对手”", hits[i], safe)
		if hits[i].size.x < HitButton.HIT - 0.5 or hits[i].size.y < HitButton.HIT - 0.5 or not hits[i].encloses(strip.groups[i].button.get_global_rect()):
			_fail("“选对手”的点击范围应不小于 110、盖住按钮，实际 %s" % hits[i])
		for control in bar_buttons:
			if hits[i].intersection(_hit(control)).has_area():
				_fail("“选对手”的点击范围不应碰到细栏的 %s" % control.name)
		for unit in strip.groups[i].units:
			if hits[i].intersection(unit.get_global_rect()).has_area():
				_fail("“选对手”的点击范围不应压住头像")
			if not strip.groups[i].panel.get_global_rect().encloses(unit.get_global_rect()):
				_fail("头像应在框里面：%s" % unit.get_global_rect())
		if strip.groups[i].tag.get_global_rect().intersects(strip.groups[i].button.get_global_rect()):
			_fail("“顺序未知”的牌子不应碰到“选对手”")
	for view in ["cards", "foe", "full"]:
		GameSettings.collapsed_view = view
		build._layout()
		if view == "full":
			_check_full_picks(build, safe)
		for picked in [-1, 1]:
			build.run.picked = picked
			build.refresh()
			await _frames(2)
			for slot in build.slots:
				_inside("收起后的卡位", Rect2(slot.global_position - slot.size / 2, slot.size), safe)
			_inside("收起后的手牌那一排", build.hand.row_rect().grow_individual(0, -12, 0, -12), safe)
			for card in strip.cards if strip.visible else []:
				_inside("对方的牌", card.get_global_rect(), safe)
			var row: FoeRow = build.battle.foe_row
			var row_hit := Rect2(row.global_position + row.hit_rect().position, row.hit_rect().size)
			for control in build.battle.find_children("*", "HitButton", true, false):
				if row_hit.intersects(_hit(control)):
					_fail("收起后对手那一行的点击范围不应碰到 %s" % control.name)
			_check_hits("收起后的战斗区", build.battle.find_children("*", "HitButton", true, false) + [build.battle.start_button])
			if row_hit.size.y < 96:
				_fail("收起后对手那一行的点击范围应不小于 96 高，实际 %s（%s）" % [row_hit.size, view])
	build.run.foes = foes
	build.run.picked = -1
	build.refresh()


## 完整对手（手机）：没有细栏，"选对手"的点击范围照样 110、在安全区里面、不压住头像、不碰齿轮和收起；金币和等级在安全区里面
func _check_full_picks(build: Control, safe: Rect2) -> void:
	build.run.picked = -1
	build.refresh()
	_inside("金币和等级", build.econ_tag.get_global_rect(), safe)
	for control in [build.get_node("Gear"), build.fold_button, build.debug_button]:
		if build.econ_tag.get_global_rect().intersects(_hit(control)):
			_fail("金币和等级不应碰到 %s" % control.name)
	for group in build.foe_strip.groups:
		var hit := Rect2(group.button.global_position + group.button.hit.position, group.button.hit.size)
		_inside("完整对手的“选对手”", hit, safe)
		if hit.size.x < HitButton.HIT - 0.5 or hit.size.y < HitButton.HIT - 0.5:
			_fail("完整对手的“选对手”点击范围应不小于 110，实际 %s" % hit)
		for unit in group.units:
			if hit.intersection(unit.get_global_rect()).has_area() or not group.panel.get_global_rect().encloses(unit.get_global_rect()):
				_fail("完整对手的头像应在框里面、不被“选对手”压住")
		for control in [build.get_node("Gear"), build.fold_button, build.debug_button]:
			if hit.intersection(_hit(control)).has_area():
				_fail("完整对手的“选对手”不应碰到 %s" % control.name)


## 调试工具（手机）：调试控制台、选的面板（拿一张牌：筛选、开关、搜索框、第一排牌）：点击范围不小于 110、不重叠，都在安全区里面
func _check_debug_safe(build: Control, safe: Rect2) -> void:
	var console: DebugConsole = build.open_console()
	await _frames(2)
	var buttons: Array = console.find_children("*", "UiButton", true, false) + console.find_children("*", "HitButton", true, false)
	_check_hits("调试控制台", buttons)
	for control in buttons:
		_inside("调试控制台的 " + control.name, _hit(control), safe)
	var chooser: ItemChooser = console.open_cards()
	await _frames(2)
	var shown: Array = chooser.shown()
	var controls: Array = chooser.find_children("*", "FilterOption", true, false) + chooser.find_children("*", "HitButton", true, false) \
		+ chooser.find_children("*", "LineEdit", true, false) + shown.filter(func(b): return b.position.y == shown[0].position.y)
	_check_hits("拿一张牌的面板", controls)
	for control in controls:
		_inside("拿一张牌的面板的 " + control.name, _hit(control), safe)
	chooser.free()


## 冒险模式新加的（手机）：选对手的一层、选天赋的弹窗（叉、收起、齿轮）、战斗结束的按钮、结算页、入口的对话框：
## 点击范围不小于 110、不重叠，都在安全区里面；天赋的叉不压住旁边的牌
func _check_adventure_safe(build: Control, view: SubViewport, safe: Rect2) -> void:
	var run: AdventureRun = build.run
	var state := run.player
	var pick: PickLayer = build.open_pick()
	await _frames(2)
	var pick_buttons: Array = ["Back", "Pick0", "Pick1"].map(func(n): return pick.find_child(n, true, false))
	_check_hits("选对手的按钮", pick_buttons)
	for control in pick_buttons:
		_inside("选对手的 " + control.name, _hit(control), safe)
	pick.free()
	# 选天赋的弹窗：叉、收起、齿轮的点击范围不小于 110、不重叠，都在安全区里面；叉不压住旁边的牌，牌在安全区里面
	state.offer_talents(1)
	build.refresh()
	# 有天赋没选：收起商店后的"选对手"灰着
	build.set_collapsed(true)
	if build.foe_strip.groups.is_empty() or build.foe_strip.groups.any(func(g): return not g.button.disabled):
		_fail("有天赋没选时，收起商店后的“选对手”应灰着")
	build.set_collapsed(false)
	var layer: TalentLayer = build.flow.open_talent()
	await _frames(3)
	var slots: Array = layer.slots
	var closes: Array = slots.filter(func(s): return s.has("close")).map(func(s): return s.close)
	if closes.size() != RunState.TALENT_SLOTS:
		_fail("选天赋时每个位置应有叉")
	_check_hits("选天赋的叉、收起、齿轮", closes + [layer.fold_button, layer.get_node("Gear")])
	_inside("选天赋的收起", _hit(layer.fold_button), safe)
	_inside("选天赋的标题", layer._head.get_global_rect(), safe)
	_inside("选天赋的齿轮", _hit(layer.get_node("Gear")), safe)
	for i in slots.size():
		_inside("天赋的牌", slots[i].card.get_global_rect(), safe)
		if layer.fold_button.get_global_rect().intersects(slots[i].card.get_global_rect()):
			_fail("收起不应压住第 %d 张天赋卡" % [i + 1])
		if not slots[i].has("close"):
			continue
		_inside("天赋的叉", _hit(slots[i].close), safe)
		for j in slots.size():
			if j != i and _hit(slots[i].close).intersects(slots[j].card.get_global_rect()):
				_fail("第 %d 个天赋的叉压住了第 %d 张牌" % [i + 1, j + 1])
	layer.free()
	state.pending_talents.clear()
	# 战斗结束的按钮（输了：重来、继续）
	state.gain("soldier")
	state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, 0])
	run.foes[1].code = "erlang / erlang / erlang"
	run.config.adventure.retries = 3  # 有次数的难度：按钮上面带提示，结束的这一块最高
	run.pick_opponent(1)
	run.battle()
	var battle: Control = load("res://scenes/battle/battle.tscn").instantiate()
	battle.options = {"sim": run.fight.sim, "lineups": {1: run.foe_lineup(1), 2: state.lineup()}, "ending": build.battle_ending}
	view.add_child(battle)
	await _frames(2)
	battle.show_result(run.fight.sim.winner, "")
	await _frames(2)
	var ending: Array = battle.ending_buttons()
	if ending.map(func(b): return String(b.name)) != ["Rewind", "Retry", "Continue"]:
		_fail("输了应有调整阵容、重来这回合、继续三个按钮，实际 %s" % [ending.map(func(b): return b.name)])
	var again: Control = battle.find_child("Replay", true, false)
	_check_hits("战斗结束的按钮", ending + [battle.get_node("Gear"), again])
	_inside("战斗结束的回放", _hit(again), safe)
	var hint: Control = battle._buttons.find_child("Hint", true, false)
	if hint == null or _hit(again).intersects(hint.get_global_rect()):
		_fail("回放的点击范围不应压住按钮上面的提示")
	for control in ending:
		_inside("战斗结束的 " + control.name, _hit(control), safe)
	battle.free()
	# 结算页、入口的对话框
	run.settle()
	run.end = "out"
	var summary := RunSummary.create(run, "user://none.json.gz")
	view.add_child(summary)
	await _frames(2)
	var summary_buttons: Array = ["MainMenu", "Record", "Again", "LineupCode", "Gear"].map(func(n): return summary.find_child(n, true, false))
	_check_hits("结算页的按钮", summary_buttons)
	for control in summary_buttons:
		_inside("结算页的 " + control.name, _hit(control), safe)
	summary.free()
	var path := RunSave.path
	RunSave.path = TestFiles.path("safe_run.json")
	run.end = ""
	run.persist = true
	run._save()
	var box := SoloSelect.open(view)
	await _frames(2)
	var box_buttons: Array = ["NewRun", "Continue", "Close", "Levels", "Records"].map(func(n): return box.find_child(n, true, false))
	_check_hits("单人模式的选择框", box_buttons)
	for control in box_buttons:
		_inside("单人模式的选择框的 " + control.name, _hit(control), safe)
	box.free()
	RunSave.clear()
	RunSave.path = path
	# 对局记录的列表、一局的页面：机器人打一局写一个记录
	var records := RunRecord.dir
	RunRecord.dir = TestFiles.path("records/safe")
	var played := AdventureRun.new(RunConfig.for_adventure(51))
	played.begin()
	RunRecord.begin(played)
	var bot := RunBot.new(played.player)
	while played.end == "":
		bot.play_round(played)
	var list := RecordList.new()
	view.add_child(list)
	while list.loading():
		await _frames(1)
	await _frames(1)
	var row: Node = list._rows.get_child(0)
	var list_buttons: Array = [list.find_child("Back", true, false), list.get_node("Gear"), row.find_child("Keep", true, false),
		row.find_child("Delete", true, false)]
	_check_hits("对局记录的列表", list_buttons)
	for control in list_buttons:
		_inside("对局记录的列表的 " + control.name, _hit(control), safe)
	list.free()
	var record_page := RecordPage.create(RunRecord.dir.path_join(RunRecord.files()[0]))
	view.add_child(record_page)
	await _frames(3)
	# 每个回合最右边一列：看战斗下面叠着"从这里开始"
	var page_buttons: Array = [record_page.find_child("Back", true, false), record_page.get_node("Gear"), record_page.find_child("Share", true, false)]
	for n in ["Round1", "Round2"]:
		var round_row: Node = record_page.find_child(n, true, false)
		page_buttons.append_array([round_row.find_child("Watch", true, false), round_row.find_child("PlayFrom", true, false)])
	_check_hits("一局的页面", page_buttons)
	for control in page_buttons:
		_inside("一局的页面的 " + control.name, _hit(control), safe)
	record_page.free()
	RunRecord.dir = records
	await _check_versus_records_safe(view, safe)


## 多人的入口（有存档时最挤）、对局记录的列表、从记录打开的名次表
func _check_versus_records_safe(view: SubViewport, safe: Rect2) -> void:
	var dir := VersusRecord.dir
	VersusRecord.dir = TestFiles.path("records/versus_safe")
	TestFiles.write(VersusSave.path, "{")
	var lobby := VersusLobby.open(view)
	await _frames(2)
	var tiles: Array = ["Create", "Join", "Resume"].map(func(n): return lobby.find_child(n, true, false))
	var small: Array = ["Close", "Edit", "Records"].map(func(n): return lobby.find_child(n, true, false))
	_check_hits("多人的入口", small)
	for control in small:
		_inside("多人的入口的 " + control.name, _hit(control), safe)
		for tile in tiles:
			if _hit(control).grow(-0.5).intersects(tile.get_global_rect()):
				_fail("多人的入口：%s 的点击范围盖住了 %s" % [control.name, tile.name])
	lobby.free()
	VersusSave.clear()
	var seats := range(8).map(func(i): return {"who": "", "name": "人机%d" % i, "avatar": "tiger", "life": 40, "rank": i + 1, "out_turn": 0, "level": 7, "talents": ["t001", "t020"],
		"earned": 300, "value": 60, "tally": {"win": 5, "loss": 3, "draw": 1}, "lineup": []})
	var path := RecordFiles.store(VersusRecord.dir, {"header": {"format": VersusRecord.FORMAT, "mode": "versus", "players": 8, "people": 0, "turn": 9, "end": "over",
		"ended": "2026-01-01T00:00:00", "mine": [], "seats": seats}, "rounds": [{"turn": 1}]})
	var list := VersusRecordList.new()
	view.add_child(list)
	while list.loading():
		await _frames(1)
	await _frames(1)
	var controls: Array = ["Back", "Gear", "Keep", "Delete"].map(func(n): return list.find_child(n, true, false))
	_check_hits("多人的对局记录的列表", controls)
	for control in controls:
		_inside("多人的对局记录的列表的 " + control.name, _hit(control), safe)
	list.free()
	var page := VersusResult.from_record(path)
	view.add_child(page)
	await _frames(2)
	controls = ["Back", "Gear", "Share"].map(func(n): return page.find_child(n, true, false))
	_check_hits("从记录打开的名次表", controls)
	for control in controls:
		# 最下面一排按钮贴着安全区的下边，点击范围可以伸到外面（同刚打完的那张）
		_inside("从记录打开的名次表的 " + control.name, control.get_global_rect() if control.name == "Share" else _hit(control), safe)
	for row in page.rows:
		_inside("从记录打开的名次表的 " + row.name, row.get_global_rect(), safe)
	page.free()
	VersusRecord.dir = dir


## 更新公告（手机）：主菜单右上角的按钮，面板的叉和目录里的每一项点击范围不小于 110、不重叠，都在安全区里面；右边的内容和正文的字号
func _check_notes_safe(view: SubViewport, safe: Rect2) -> void:
	var menu: Control = load("res://scenes/menu/menu.tscn").instantiate()
	view.add_child(menu)
	await _frames(2)
	var button: Button = menu.get_node("UpdateNotes")
	_check_hits("主菜单的更新公告", [button])
	_inside("主菜单的更新公告", _hit(button), safe)
	var panel: UpdateNotesPanel = menu.open_notes()
	await _frames(2)
	var buttons: Array = [panel.find_child("Close", true, false)] + panel.find_child("List", true, false).get_children()
	_check_hits("更新公告", buttons)
	for control in buttons:
		_inside("更新公告的 " + control.name, _hit(control), safe)
	_inside("更新公告的内容", panel.find_child("Scroll", true, false).get_global_rect(), safe)
	var text: RichTextLabel = panel.find_child("Content", true, false).find_children("Text", "RichTextLabel", true, false)[0]
	if text.get_theme_font_size("normal_font_size") < 29:
		_fail("更新公告的正文在手机上应不小于 29 号（说明面板的正文），实际 %d" % text.get_theme_font_size("normal_font_size"))
	menu.free()


## 松手的范围和画出来的一样铺到屏幕边：拖手牌，指针在安全区外面的右下角是卖出（松手就卖掉）、在手牌下面的边上和两边的空带下面是放回手牌
func _check_edge_drops(build: Control, view: SubViewport) -> void:
	build.state.gain("soldier")
	build.refresh()
	await _frames(1)
	var board: BuildBoard = build.board
	var hot_at := func(p: Vector2) -> Variant:
		board.drag_to(p)
		return board.layer.hot.get("target") if board.layer else null
	board.start_drag(board.hand_node.player_hand[-1])
	var corner := Vector2(view.size) - Vector2(4, 4)
	var got := [hot_at.call(corner), hot_at.call(Vector2(board.hand_zone.get_center().x, view.size.y - 4)),
		hot_at.call(Vector2(board.band_zones[0].get_center().x, view.size.y - 4)), hot_at.call(Vector2(board.band_zones[1].get_center().x, view.size.y - 4))]
	if got != ["sell", "hand", "hand", "hand"]:
		_fail("安全区外面：右下角应是卖出，手牌、两边的空带下面应是放回手牌，实际 %s" % [got])
	var count: int = build.state.hand.size()
	board.drag_to(corner)
	board.finish_drag()
	await _frames(1)
	if build.state.hand.size() != count - 1:
		_fail("松在安全区外面的右下角应卖掉这张牌")


## 手机上一个控件的点击范围（全局坐标）
func _hit(control: Control) -> Rect2:
	var r := Rect2(-control.hit_pad, control.size + control.hit_pad * 2) if control is HitButton else HitButton.hit_rect(control, true)
	return Rect2(control.global_position + r.position, r.size)


func _inside(label: String, rect: Rect2, safe: Rect2) -> void:
	if not safe.grow(0.5).encloses(rect):
		_fail("%s 应在安全区里面，实际 %s，安全区 %s" % [label, rect, safe])


## 一组按钮：点击范围都不小于 110，两两不重叠
func _check_hits(label: String, controls: Array) -> void:
	var rects := controls.map(_hit)
	for i in rects.size():
		if rects[i].size.x < HitButton.HIT - 0.5 or rects[i].size.y < HitButton.HIT - 0.5:
			_fail("%s 第 %d 个的点击范围 %s 小于 110" % [label, i + 1, rects[i].size])
		for j in range(i + 1, rects.size()):
			if rects[i].intersection(rects[j]).has_area():
				_fail("%s 第 %d、%d 个的点击范围重叠" % [label, i + 1, j + 1])
