class_name RecordPage
extends Control
## 一局的对局记录（docs/design/ui.md 6.10）：整屏的页面，左上角返回（回到打开它的那一页：列表或结算页），右上角齿轮。
## 标题是怎么结束的（通关、出局、止步、未完成），旁边结束的时间和难度。
## 上面一块概况：打到第几回合、胜场、回合进度（RoundTrack）、"分享"（PC 打开文件夹并选中这个文件，Android 调系统的分享）；
## 下面拿到的天赋（徽章和说明）；有不能重看的战斗时一句：战斗规则变了是"来自旧版本，不能重看战斗"，
## 有的回合里有现在没有的卡是"来自旧版本，灰着的战斗不能重看"。
## 下面每个回合一行：回合数；选的对手（强弱的牌子、当时看不全的下面是看法的图标，阵容的头像是全部）和它的奖励
## （卡包、强的另给的金币，精英是精英的图标，首领是王冠；结算时没拿到的淡，按 AdventureRun.payout_of）；我方开战时的阵容；结果；
## （头像点一下是这张牌带着装备、带着当时的加成的细看）
## 调整阵容、重来这回合、再战各几次（RunRecord.redos，有才画）；这一回合拿到的天赋（有才画）；这一回合选的事件（图标，放弃了的淡；有才画）；
## （天赋、事件：PC 悬停、手机点一下弹出天赋的小牌子（同左下角牌子上悬停的）、事件卡（这个回合的数，不标当时选的选项），
## 移开、点别处、滚动时关掉）
## 开战时的金币、等级、生命；"看战斗"。精英的回合：牌子写"精英"，卡包的位置是精英的图标。
## 点一下对手的强弱的牌子（连下面看法的图标那一列）、我方的"我方"那块牌子，复制这一方的阵容码（显示的那个阵容，只有角色和装备，
## 不带加成的标签）：它上面飘一句"已复制阵容码"；有现在认不得的卡时抖一下、不复制。拖动照常滚动。
## 结果是调试的赢、输（不开战）的回合：结果的右下角一个小的调试标记，没有"看战斗"。
## 每个回合最右边"看战斗"下面一个"从这里开始"（从这个回合开始的那一刻接着打）；没打完的记录最后一个回合另有"接着打"
## （回到记录停下的那一刻；这个回合没有做过事时不放）。接不了的（同读档的规则）按钮暗着，点了说原因；有正在打的一局时先确认一次。
## 接出来的一局不给局外的奖励（AdventureRun.from）。
## 不展示买卖、摆阵这些操作。
## "看战斗"播这个回合最后一次开战的那一场（按记录里的双方阵容重算），速度、跳过照常，播完只有"返回"，回到这一页。
## 战斗规则的版本不一样、双方有认不得的卡、这个回合没开战时灰着（RunRecord.watchable）；只是数值变了的照样能点，
## 重算出来的结果和记录里的不一样时提示一句"数据变了，这场战斗和当时不一样"，不播。

signal back
## 看战斗：options 交给战斗页面（只有算好的结算，播完是"返回"）
signal start_battle(options: Dictionary)
## 从第 index 个回合接着打（redo 为真是"接着打"：回到记录停下的那一刻）
signal play_from(index: int, redo: bool)

const RED := Color("ff8a72")
## 最宽多少（手机上是安全区里能放的宽度）
const MAX_WIDTH := {false: 1800.0, true: 2400.0}
const ROW := {false: 96.0, true: 118.0}
const PORTRAIT := {false: 40.0, true: 46.0}
const GAP := 16
## 弹出的事件卡的高
const EVENT_CARD := 360.0
## 复制了阵容码之后那一句停多久（最后一段淡掉）
const COPIED_TIME := 1.2
const BACK_ICON := preload("res://assets/ui/icons/back.png")
const SHARE := preload("res://assets/ui/icons/share.png")
const REWIND := preload("res://assets/ui/icons/back.png")
const RETRY := preload("res://assets/ui/icons/refresh.png")
const REMATCH := preload("res://assets/ui/icons/tier_elite.png")
const PLAY := preload("res://assets/ui/icons/play.png")
const DEBUG := preload("res://assets/ui/icons/debug.png")
## 调试的标记的颜色
const DEBUG_TINT := Color("8fd3ff")

## 分享的高；最右边一列按钮之间的空（手机上点击范围 110 不重叠）（PC、手机）
const SHARE_H := {false: 66.0, true: HitButton.PHONE_BUTTON}
const ACTIONS_GAP := {false: 6.0, true: HitButton.HIT - HitButton.PHONE_BUTTON}

## 记录文件的路径
var path := ""
## 读出来的记录（读不了是 {}）、它的概况（RunRecord.overview）
var record := {}
var info := {}
var _head := HBoxContainer.new()
## 概况、每个回合一行的滚动列表（读不了记录时都没有）
var _summary: TilePanel
var _scroll: ScrollContainer
var _rows: VBoxContainer
## 弹出的天赋的小牌子、事件卡（开着时）和它指着的那个图标
var _popup: Control
var _popup_source: Control
## 最近一次复制的阵容码（没复制过是 ""）
var copied := ""


static func create(path_: String) -> RecordPage:
	var page := RecordPage.new()
	page.path = path_
	page.record = RunRecord.read(path_)
	if page.record:
		page.info = RunRecord.overview(page.record)
	return page


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_add_background()
	_build_head()
	GameMenu.add_gear(self, open_menu)
	if record:
		_summary = _build_summary()
		add_child(_summary)
		# 天赋那一行按宽度折行，折完高度才定：变了再排一次
		_summary.minimum_size_changed.connect(_layout.call_deferred)
		_scroll = ScrollContainer.new()
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll.get_v_scroll_bar().value_changed.connect(func(_v): close_popup())
		add_child(_scroll)
		_rows = VBoxContainer.new()
		_rows.size_flags_horizontal = SIZE_EXPAND_FILL
		_rows.add_theme_constant_override("separation", 10)
		_scroll.add_child(_rows)
		for i in record.rounds.size():
			_rows.add_child(_row(record.rounds[i], i))
	resized.connect(_layout)
	_layout()


## 齿轮菜单：继续、设置、返回
func open_menu() -> GameMenu:
	var menu := GameMenu.open(self)
	menu.back_pressed.connect(func(): back.emit())
	return menu


## 看一个回合最后一次开战的那一场：按记录里的双方阵容重算（对手是第 1 方），交给战斗页面
func watch(round: Dictionary) -> void:
	var fight: Dictionary = round.battles[-1]
	var enemy := RunRecord.lineup_of(fight.enemy)
	var mine := RunRecord.lineup_of(fight.mine)
	var sim := BattleSim.simulate(enemy, mine)
	if not RunRecord.same_fight(fight, sim):
		Dialog.notice(self, tr("ui.dialog.hint"), tr("ui.records.changed"))
		return
	start_battle.emit({"sim": sim, "lineups": {1: enemy, 2: mine}})


## 从第 index 个回合接着打：接不了的说原因；有正在打的一局时先确认一次（会放弃它）
func start_from(index: int, redo := false) -> void:
	var why := RunRecord.can_continue(record, record.rounds[index])
	if why:
		Dialog.notice(self, tr("ui.dialog.hint"), tr("ui.records.cannot_" + why))
		return
	if RunSave.check() == "":
		var ok: bool = await Dialog.confirm(self, tr("ui.records.replace_title"), tr("ui.records.replace_text"), "ui.dialog.confirm", true).closed
		if not ok:
			return
	play_from.emit(index, redo)


## 分享这个文件：Android 调系统的分享，别的平台打开文件夹并选中它；分享不了时说一句
func share() -> void:
	if OS.get_name() == "Android":
		if not _share_android(ProjectSettings.globalize_path(path)):
			Dialog.notice(self, tr("ui.dialog.hint"), tr("ui.records.share_failed"))
		return
	OS.shell_show_in_file_manager(ProjectSettings.globalize_path(path))


## Android：用系统的分享发这个文件（经过 FileProvider 给一个 content:// 地址）。Godot 没有现成的接口，用 JavaClassWrapper 调；
## 哪一步拿不到（没有 AndroidRuntime、FileProvider 没配）就返回 false。还没在真机上试过
static func _share_android(file_path: String) -> bool:
	if not Engine.has_singleton("AndroidRuntime"):
		return false
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	var provider = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	var intent_class = JavaClassWrapper.wrap("android.content.Intent")
	if activity == null or provider == null or intent_class == null:
		return false
	var file = JavaClassWrapper.wrap("java.io.File").File(file_path)
	var uri = provider.getUriForFile(activity, activity.getPackageName() + ".fileprovider", file)
	if uri == null:
		return false
	var intent = intent_class.Intent()
	intent.setAction(intent_class.ACTION_SEND)
	intent.setType("application/gzip")
	intent.putExtra(intent_class.EXTRA_STREAM, uri)
	intent.addFlags(intent_class.FLAG_GRANT_READ_URI_PERMISSION)
	activity.startActivity(intent_class.createChooser(intent, UiLabel.translate("ui.records.share")))
	return true


# ---- 内部 ----

func _add_background() -> void:
	var background := TextureRect.new()
	background.texture = preload("res://assets/backgrounds/battle.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	background.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(background)
	var shade := ColorRect.new()
	shade.color = Color(0.016, 0.02, 0.05, 0.82)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)


## 左上角：返回、标题（怎么结束的）、结束的时间和难度
func _build_head() -> void:
	_head.add_theme_constant_override("separation", 22)
	_head.mouse_filter = MOUSE_FILTER_IGNORE
	var back_button := HitButton.make(BACK_ICON, GameMenu.GEAR_SIZE)
	back_button.name = "Back"
	back_button.pressed.connect(func(): back.emit())
	_head.add_child(back_button)
	if record.is_empty():
		_head.add_child(UiLabel.title("ui.records.broken", 46))
		add_child(_head)
		return
	var look: Array = RecordList.ENDS.get(info.end, RecordList.ENDS.abandon)
	var title := UiLabel.title(look[1], 46)
	title.name = "Title"
	_head.add_child(title)
	var sub := UiLabel.make("%s · %s" % [RecordList.short_time(info.ended), RecordList.difficulty_name(info.difficulty)],
		UiStyle.SANS_MEDIUM, 26, Color(1, 0.94, 0.84, 0.75))
	sub.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(sub)
	add_child(_head)


## 概况：怎么结束的图标、回合、胜场、回合进度、分享；下面天赋（徽章和说明）、不能重看战斗时一句
func _build_summary() -> TilePanel:
	var panel := TilePanel.new()
	panel.name = "Summary"
	panel.margins = Vector2(30, 18)
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 14)
	var top := HBoxContainer.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 30)
	var look: Array = RecordList.ENDS.get(info.end, RecordList.ENDS.abandon)
	top.add_child(_icon(RunLook.icon_of(look[0]), 72))
	var total: int = RunConfig.load_adventure(info.difficulty).rounds.size() if RunConfig.has_difficulty(info.difficulty) else info.turn
	top.add_child(_stat("ui.adventure.round", RunLook.round_value(info.turn, total, 44)))
	top.add_child(_stat("ui.adventure.wins", UiLabel.make(str(info.wins), UiStyle.SANS_BOLD, 44, Color.WHITE)))
	var track := RoundTrack.new()
	track.name = "Track"
	track.icon = 34.0
	track.show_record(info)
	track.size_flags_horizontal = SIZE_EXPAND_FILL
	track.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(track)
	var share_button := UiButton.make("ui.records.share", &"", Vector2(170, SHARE_H[global_var.touch]), 26)
	share_button.name = "Share"
	share_button.icon = SHARE
	share_button.touch_hit = true
	share_button.focus_mode = FOCUS_NONE
	share_button.size_flags_vertical = SIZE_SHRINK_CENTER
	share_button.pressed.connect(share)
	top.add_child(share_button)
	column.add_child(top)
	var talents := HFlowContainer.new()
	talents.name = "Talents"
	talents.mouse_filter = MOUSE_FILTER_IGNORE
	talents.add_theme_constant_override("h_separation", 30)
	talents.add_theme_constant_override("v_separation", 8)
	for id in info.talents:
		var item := HBoxContainer.new()
		item.mouse_filter = MOUSE_FILTER_IGNORE
		item.add_theme_constant_override("separation", 10)
		item.add_child(TalentBadge.make(id, 48))
		var desc := TalentTip.desc_label(id, 20, 0.85)
		desc.custom_minimum_size.x = 380
		desc.size_flags_vertical = SIZE_SHRINK_CENTER
		item.add_child(desc)
		talents.add_child(item)
	if info.talents:
		column.add_child(talents)
	# 不能重看的战斗：战斗规则变了是全部，有认不得的卡是那几个回合
	var reasons: Array = record.rounds.map(func(r): return RunRecord.watchable(record, r))
	if "battle" in reasons or "cards" in reasons:
		var note := UiLabel.make(tr("ui.records.old" if "battle" in reasons else "ui.records.old_some"), UiStyle.SERIF, 24, RED)
		note.name = "OldNote"
		column.add_child(note)
	panel.add_child(column)
	return panel


func _stat(key: String, value: Control) -> VBoxContainer:
	var box := UiLabel.stat(key, value)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	return box


## 一个回合一行（第 index 个回合）
func _row(round: Dictionary, index: int) -> TilePanel:
	var touch: bool = global_var.touch
	var row := TilePanel.new()
	row.name = "Round%d" % round.turn
	row.margins = Vector2(22, 8)
	row.custom_minimum_size.y = ROW[touch]
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", GAP)
	var turn := UiLabel.make(str(round.turn), UiStyle.SANS_BOLD, 34, Color.WHITE)
	turn.custom_minimum_size.x = 50
	turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn.size_flags_vertical = SIZE_SHRINK_CENTER
	line.add_child(turn)
	var picked: int = round.picked
	var foe: Dictionary = round.foes[picked] if picked >= 0 and picked < round.foes.size() else {}
	var battles: Array = round.battles
	# 对手：强弱的牌子、阵容（开战过的按最后一次开战，没开战的按阵容码）、赢了给的卡包（没赢的淡）
	var foe_box := HBoxContainer.new()
	foe_box.name = "Foe"
	foe_box.mouse_filter = MOUSE_FILTER_IGNORE
	foe_box.add_theme_constant_override("separation", 10)
	foe_box.custom_minimum_size.x = 120 + 7 * (PORTRAIT[touch] + 4)
	if foe:
		var enemy: Array = RunRecord.lineup_of(battles[-1].enemy) if battles else AdventureRun.lineup_of(foe.code)
		var tier := _tier(foe)
		_copy_on_tap(tier, enemy)
		foe_box.add_child(tier)
		foe_box.add_child(_units(enemy))
	line.add_child(foe_box)
	# 对手的奖励和另给的金币（金币那一格的宽每行都留着，各列对齐）；结算时没拿到的淡
	var reward := HBoxContainer.new()
	reward.name = "Reward"
	reward.mouse_filter = MOUSE_FILTER_IGNORE
	reward.add_theme_constant_override("separation", 4)
	reward.custom_minimum_size.x = 56 + 4 + Coin.amount_width(FoeRow.COIN[touch], "00", FoeRow.COIN_FONT[touch]) + 4
	var pack := _icon(FoeRow.reward_texture(foe) if foe else null, 56)
	pack.name = "Pack"
	var pay := _paid(round, foe)
	pack.modulate = Color.WHITE if pay.pack != "" or pay.reward or pay.end == "clear" else Color(0.55, 0.55, 0.6, 0.55)
	reward.add_child(pack)
	var gold := FoeRow.gold_tag(int(foe.gold), pay.gold == 0) if foe else null
	if gold:
		reward.add_child(gold)
	line.add_child(reward)
	# 我方开战时的阵容
	var mine := HBoxContainer.new()
	mine.mouse_filter = MOUSE_FILTER_IGNORE
	mine.add_theme_constant_override("separation", 10)
	mine.custom_minimum_size.x = 90 + 7 * (PORTRAIT[touch] + 4)
	if round.lineup:
		var tag := UiLabel.ally_tag(tr("ui.board.ally"))
		tag.add_theme_font_size_override("font_size", 20)
		# 牌子放在一整行高的格子里：点的范围上下是整行
		var ally := CenterContainer.new()
		ally.name = "Ally"
		ally.add_child(tag)
		var units := RunRecord.lineup_of(round.lineup)
		_copy_on_tap(ally, units)
		mine.add_child(ally)
		mine.add_child(_units(units))
	line.add_child(mine)
	var result := _icon(RunLook.icon_of("round_" + round.result) if round.result else null, 48)
	result.name = "Result"
	if round.debug:
		var mark := _icon(DEBUG, 24)
		mark.name = "DebugMark"
		mark.modulate = DEBUG_TINT
		mark.position = Vector2(30, 28)
		mark.size = mark.custom_minimum_size
		result.add_child(mark)
	line.add_child(result)
	# 调整阵容、重来这回合、再战各几次（有才画）
	var again := HBoxContainer.new()
	again.name = "Again"
	again.mouse_filter = MOUSE_FILTER_IGNORE
	again.add_theme_constant_override("separation", 6)
	again.custom_minimum_size.x = 100
	var redos := RunRecord.redos(round)
	for kind in [[REWIND, redos.rewind], [RETRY, redos.retry], [REMATCH, redos.rematch]]:
		if kind[1] > 0:
			var icon := _icon(kind[0], 26)
			icon.modulate = Color(1, 1, 1, 0.75)
			again.add_child(icon)
			var count := UiLabel.make(str(kind[1]), UiStyle.SANS_BOLD, 22, Color(1, 1, 1, 0.85))
			count.size_flags_vertical = SIZE_SHRINK_CENTER
			again.add_child(count)
	line.add_child(again)
	# 这一回合拿到的天赋
	var talents := HBoxContainer.new()
	talents.name = "Talents"
	talents.mouse_filter = MOUSE_FILTER_IGNORE
	talents.custom_minimum_size.x = 48
	for id in round.talents:
		var badge := TalentBadge.make(id, 44)
		badge.size_flags_vertical = SIZE_SHRINK_CENTER
		if TalentDB.has(id):
			_watch_popup(badge, TalentTip.make.bind([id]))
		talents.add_child(badge)
	line.add_child(talents)
	# 这一回合的事件（选了的那个；放弃了的淡）
	var event: Dictionary = round.event
	var event_icon := _icon(EventCard.icon(event.event) if event.event != "" else null, 48)
	event_icon.name = "Event"
	event_icon.modulate.a = 0.45 if event.end == "skip" else 1.0
	if EventDB.has(event.event):
		_watch_popup(event_icon, _event_card.bind(event.event, int(round.turn)))
	line.add_child(event_icon)
	# 金币、等级、生命（开战时的，没开战的是回合开始时的）
	var stats: Dictionary = round.at_battle if round.at_battle else round.at_start
	line.add_child(_stats(stats))
	# 最右边一列：看战斗（调试的赢、输的回合没有），下面叠"从这里开始""接着打"，按钮矮一点
	var actions := VBoxContainer.new()
	actions.name = "Actions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", int(ACTIONS_GAP[touch]))
	actions.custom_minimum_size.x = 150
	actions.size_flags_vertical = SIZE_SHRINK_CENTER
	if not round.debug:
		var watch_button := _action_button("Watch", "ui.records.watch")
		watch_button.icon = PLAY
		watch_button.disabled = RunRecord.watchable(record, round) != ""
		watch_button.pressed.connect(watch.bind(round))
		actions.add_child(watch_button)
	_add_continue_buttons(actions, round, index)
	line.add_child(actions)
	row.add_child(line)
	return row


## 最右边那一列的一个按钮（几个叠在一起，PC 上矮一点）
func _action_button(name_: String, key: String) -> UiButton:
	var height: float = HitButton.PHONE_BUTTON if global_var.touch else 42.0
	var button := UiButton.make(key, &"SmallButton", Vector2(0, height), 0 if global_var.touch else 20)
	button.name = name_
	button.touch_hit = true
	button.focus_mode = FOCUS_NONE
	return button


## "从这里开始"；没打完的记录最后一个回合（这个回合做过事）另有"接着打"。接不了的暗着（点了说原因）
func _add_continue_buttons(actions: VBoxContainer, round: Dictionary, index: int) -> void:
	var buttons := [["PlayFrom", "ui.records.play_from", false]]
	if index == record.rounds.size() - 1 and not record.header.end in ["out", "clear", "stop"] and RunRecord.redo_ops(round):
		buttons.append(["PlayOn", "ui.records.play_on", true])
	var blocked := RunRecord.can_continue(record, round) != ""
	for spec in buttons:
		var button := _action_button(spec[0], spec[1])
		button.modulate.a = 0.45 if blocked else 1.0
		button.pressed.connect(start_from.bind(index, spec[2]))
		actions.add_child(button)


## 一排头像（点一下是细看）
func _units(lineup: Array) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	for unit in lineup:
		var portrait := UnitPortrait.unit(unit, PORTRAIT[global_var.touch], self)
		portrait.size_flags_vertical = SIZE_SHRINK_CENTER
		box.add_child(portrait)
	return box


## 天赋的徽章、事件的图标弹出 make() 做的那一块：PC 悬停时开、移开关；手机点一下开（再点一下关）。mouse_filter 是 PASS，滚动照常
func _watch_popup(control: Control, make: Callable) -> void:
	control.mouse_filter = MOUSE_FILTER_PASS
	control.mouse_entered.connect(func():
		if not global_var.touch:
			open_popup(control, make.call()))
	control.mouse_exited.connect(func():
		if not global_var.touch and _popup_source == control:
			close_popup())
	_on_tap(control, func():
		if not global_var.touch:
			return
		if _popup_source == control:
			close_popup()
		else:
			open_popup(control, make.call()))


## 点一下（按下又松开、移动不超过点一下的距离）control 时调 action；拖动不算，照常滚动（mouse_filter 是 PASS）
func _on_tap(control: Control, action: Callable) -> void:
	control.mouse_filter = MOUSE_FILTER_PASS
	var press := {}
	control.gui_input.connect(func(event: InputEvent):
		if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			return
		if event.pressed:
			press["at"] = event.global_position
		elif press.has("at"):
			var moved: bool = event.global_position.distance_to(press.at) > CardPeek.TAP_DISTANCE
			press.clear()
			if not moved:
				Audio.play("click")
				action.call())


## 点一下 control 复制这一方的阵容码（lineup 是 BattleSim 的格式，标签不管）；PC 上指针是手的样子
func _copy_on_tap(control: Control, lineup: Array) -> void:
	control.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_on_tap(control, copy_lineup.bind(control, lineup))


## 复制一方的阵容码（只有角色和装备）：放进剪贴板（没有剪贴板的平台不放），source 上面飘一句"已复制阵容码"；
## 有现在认不得的卡时 source 抖一下、不复制。返回复制的阵容码，没复制是 ""
func copy_lineup(source: Control, lineup: Array) -> String:
	if lineup.is_empty() or lineup.any(func(u): return not CardDB.has(u[0]) or u[1] != "" and not CardDB.has(u[1])):
		UiDraw.shake(source)
		return ""
	copied = LineupCode.write(lineup)
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(copied)
	_copied_note(source)
	return copied


## 复制了之后的那一句：深色的圆角字条，摆在 source 里看得见的那块牌子（第一个子节点）正上方（出不了屏幕），停一下淡掉；同一时间只有一句
func _copied_note(source: Control) -> void:
	var old := get_node_or_null("Copied")
	if old:
		old.free()
	var note := PanelContainer.new()
	note.name = "Copied"
	note.mouse_filter = MOUSE_FILTER_IGNORE
	note.z_index = 100
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.04, 0.094, 0.94)
	box.border_color = Color(UiStyle.GOLD, 0.7)
	box.set_border_width_all(1)
	box.set_corner_radius_all(18)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	note.add_theme_stylebox_override("panel", box)
	note.add_child(UiLabel.make(tr("ui.records.copied"), UiStyle.SANS_MEDIUM, 22, Color("ffe7a8")))
	add_child(note)
	note.size = note.get_combined_minimum_size()
	var anchor: Control = source.get_child(0) if source.get_child_count() > 0 else source
	var rect := anchor.get_global_rect()
	var at := Vector2(rect.get_center().x - note.size.x / 2, rect.position.y - note.size.y - 6)
	note.position = at.clamp(Vector2.ZERO, size - note.size)
	var tween := note.create_tween()
	tween.tween_interval(COPIED_TIME * 0.7)
	tween.tween_property(note, "modulate:a", 0.0, COPIED_TIME * 0.3)
	tween.tween_callback(note.queue_free)


## 弹出 popup（天赋的小牌子、事件卡）指着 source：摆在它右边（放不下时左边），上下对着它的中间，不出安全区；天赋的小牌子带尖角。
## 已经开着的先关掉
func open_popup(source: Control, popup: Control) -> void:
	close_popup()
	_popup = popup
	_popup_source = source
	popup.z_index = 100
	add_child(popup)
	TalentTip.beside(popup, source.get_global_rect(), SafeArea.rect(get_viewport()))


func close_popup() -> void:
	if _popup and is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null
	_popup_source = null


## 事件卡（第 turn 回合的数；精英赢了给的按下一回合）：不接收输入
func _event_card(id: String, turn: int) -> EventCard:
	var card := EventCard.make(EventDB.on_turn(EventDB.event(id), turn))
	card.name = "EventPopup"
	card.mouse_filter = MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(TalentCard.ASPECT, 1) * EVENT_CARD
	return card


## 弹出来的点别处关掉（点在别的天赋、事件上时，松开再开那一个）
func _input(event: InputEvent) -> void:
	if _popup and event is InputEventMouseButton and event.pressed and not _popup_source.get_global_rect().has_point(event.global_position):
		close_popup()


## 金币（金币图标加数）、等级（"N 级"）、生命（一颗心加数）
func _stats(stats: Dictionary) -> Control:
	var box := Control.new()
	box.name = "Stats"
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(200, 40)
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.draw.connect(func():
		var y := box.size.y / 2
		var x := 14.0
		x += Coin.draw_amount(box, Vector2(x, y), 13, str(stats.gold), 24, Color.WHITE) + 24
		var level := "%d %s" % [stats.level, tr("ui.records.level")]
		box.draw_string(UiStyle.SANS_BOLD, Vector2(x, y + 9), level, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
		x += UiStyle.SANS_BOLD.get_string_size(level, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 24
		box.draw_texture_rect(RunLook.icon_of("life_full"), Rect2(x, y - 14, 28, 28), false)
		box.draw_string(UiStyle.SANS_BOLD, Vector2(x + 34, y + 9), str(stats.life), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE))
	return box


## 这个回合结算时给了什么（AdventureRun.payout_of：这一档的规则、开战时的生命；精英的奖励只看给不给）；
## 没选对手、还没结算的是什么都没给
func _paid(round: Dictionary, foe: Dictionary) -> Dictionary:
	var difficulty: String = record.header.difficulty
	if foe.is_empty() or round.result == "" or not RunConfig.has_difficulty(difficulty):
		return {"pack": "", "gold": 0, "reward": [], "end": ""}
	var life := int(round.at_battle.get("life", round.at_start.life))
	return AdventureRun.payout_of(RunConfig.load_adventure(difficulty), foe, round.result, life, [foe.get("elite", "")])


## 强弱的牌子；当时看不全的对手，下面是那时的看法的图标（PC 悬停写是哪一种）
func _tier(foe: Dictionary) -> VBoxContainer:
	var tier := VBoxContainer.new()
	tier.mouse_filter = MOUSE_FILTER_IGNORE
	tier.alignment = BoxContainer.ALIGNMENT_CENTER
	tier.add_theme_constant_override("separation", 4)
	tier.add_child(TierBadge.make(AdventureRun.foe_kind(foe), 18, true))
	if foe.view != "all":
		var view := _icon(FoeRow.VIEW_ICONS[foe.view], 26)
		view.name = "View"
		view.modulate = FoeRow.VIEW_TINT
		view.size_flags_horizontal = SIZE_SHRINK_CENTER
		view.mouse_filter = MOUSE_FILTER_PASS
		view.tooltip_text = tr("ui.difficulty.view_" + foe.view)
		tier.add_child(view)
	return tier


func _icon(texture: Texture2D, side: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(side, side)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	return icon


func _layout() -> void:
	var safe := SafeArea.margins(get_viewport())
	var top: float = HitButton.top_inset() + safe.top
	_head.position = Vector2(safe.left + GameMenu.GEAR_INSET.x, top)
	_head.size = _head.get_combined_minimum_size()
	if record.is_empty():
		return
	var width: float = minf(MAX_WIDTH[global_var.touch], size.x - safe.left - safe.right - 80)
	var left: float = safe.left + (size.x - safe.left - safe.right - width) / 2
	var y: float = top + GameMenu.GEAR_SIZE + 28
	_summary.position = Vector2(left, y)
	_summary.size = Vector2(width, 0)
	_summary.size = Vector2(width, _summary.get_combined_minimum_size().y)
	y += _summary.size.y + 16
	_scroll.position = Vector2(left, y)
	_scroll.size = Vector2(width + 20, size.y - y - maxf(20.0, safe.bottom))
