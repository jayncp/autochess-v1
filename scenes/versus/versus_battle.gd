class_name VersusBattle
extends Control
## 多人的战斗页上多出来的（样稿 mockups/versus/battle_fight、mirror、other、wait），战斗页（battle.gd）按 options.versus.head 放它：
## - 右上角齿轮下面的玩家的一列（VersusRail，位置同备战页）：正在看的那一场的两个人亮框，打完的赢了带"胜"、输了压暗；点一格切到他那一场；
## - 左边双方的头像圈、名字、等级和生命（打镜像时紫圈、名字后面"镜像"），换掉单人的旗帜；
## - 中间一带右边：现在的倍速、阶段过了多久（每一场都演完了换成红色的 3、2、1，数完换阶段），下面这一轮的几场各一块"甲 对 乙"：打完的赢家头像上有"胜"、输的变灰，正在看的亮着；
##   点一块切过去看，就是换一份结算、定位到现在这一秒（battle_manager.show_fight）。自己那一场排在第一个；
##   再下面一行是玩家列表的按钮，看着别人的一场时左边多一个"回到自己"（观战的没有）；
## - 结果下面谁扣了多少生命（damage，放进战斗页的状态区）；不是自己的一场，结果写"某某 胜"；
## - 胜负的那一声：只在自己那一场（观战的是所看的座位那一场）演完的那一刻正看着它时响一次；正看着别的不响，切回来也不补；
##   卡住、重连过来时早就演完了的不响。
## 每一场的结算由客户端拿双方的阵容自己算（战斗是确定性的），第一次看到那一场时算，之后留着。

const FACE := {false: 84.0, true: 92.0}
const SMALL := {false: 48.0, true: 54.0}
const PILL_H := 54.0
const CHIP := {false: Vector2(168, 76), true: Vector2(180, 80)}
const GAP := 10.0
## 小牌子下面那一行按钮的高、离小牌子多远
const BUTTON_H := 60.0
const BUTTON_GAP := 12.0
## 两边的名字最宽
const NAME_W := 122.0

var client: VersusClient
## 正在看第几场（view.fights 的下标）、自己的（观战的是所看的座位的）是第几场
var shown := -1
var own := -1
## 所看的座位（换了就换成他的一场：接管了座位）
var seat := -1
## 战斗页
var battle: Control
## 结果下面的一行
var damage := HBoxContainer.new()
## 每一场的一块，按 view.fights 的下标
var chips := {}
var rail := VersusRail.new()
var list_button := VersusButton.make_icon(VersusLook.icon("users"))
var back_button := VersusButton.new()
var players: PlayerList
var pill := Control.new()
var _names: Array[VBoxContainer] = [VBoxContainer.new(), VBoxContainer.new()]
var _paused := PanelContainer.new()
var _sims := {}
var _key := ""
## 收到了新的状态，开着的玩家列表要跟着变
var _stale := false
## 那一条现在写的：[几倍速, 阶段的第几秒, 倒数几]，不在倒数时最后一项是 0
var _pill_key := []
var _place := []
## 上一次是阶段的第几秒
var _was := 0.0


## 战斗阶段的一页；fights 是空的时候不要建
static func create(client_: VersusClient) -> VersusBattle:
	var head := VersusBattle.new()
	head.name = "VersusBattle"
	head.client = client_
	var view := client_.view()
	head.own = own_of(view)
	head.seat = view.seat
	head.shown = head.own
	head._was = view.elapsed
	return head


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for k in 2:
		_names[k].name = ["Top", "Bottom"][k]
		_names[k].mouse_filter = MOUSE_FILTER_IGNORE
		_names[k].add_theme_constant_override("separation", 4)
		add_child(_names[k])
	pill.name = "Pill"
	pill.mouse_filter = MOUSE_FILTER_IGNORE
	pill.draw.connect(_draw_pill)
	pill.z_index = 21  # 结束时的暗底（battle.gd 的 ENDING_Z）上面
	add_child(pill)
	list_button.name = "List"
	list_button.pressed.connect(open_players)
	back_button.name = "Back"
	back_button.theme_type_variation = &"PrimaryButton"
	back_button.focus_mode = FOCUS_NONE
	back_button.text = "ui.versus.back_to_mine"
	back_button.icon = VersusLook.icon("home")
	back_button.add_theme_constant_override("icon_max_width", 28)
	back_button.add_theme_constant_override("h_separation", 8)
	back_button.add_theme_font_size_override("font_size", 26)
	back_button.visible = false
	back_button.pressed.connect(func(): watch(own))
	rail.pressed.connect(func(i: int): _switch(fight_of(client.view(), i)))
	for control in [list_button, back_button, rail]:
		control.z_index = 21
		add_child(control)
	damage.name = "Damage"
	damage.mouse_filter = MOUSE_FILTER_IGNORE
	damage.alignment = BoxContainer.ALIGNMENT_CENTER
	damage.add_theme_constant_override("separation", 34)
	damage.visible = false
	NetHint.style_pill(_paused, UiLabel.make("ui.versus.paused", UiStyle.SERIF_HEAVY, 40, Color("fff3d0")), VersusLook.icon_rect("pre_battle", 44, UiStyle.GOLD))
	_paused.name = "Paused"
	_paused.visible = false
	add_child(_paused)


# ---------- 哪一场、谁在下面 ----------

## 第 i 个座位自己的那一场是第几场；别人打他的镜像的那一场不算；没有（出局了）是 -1
static func fight_of(view: Dictionary, i: int) -> int:
	return view.fights.find_custom(func(f): return f.a == i or f.b == i and not f.mirror)


## 所看的座位的那一场
static func own_of(view: Dictionary) -> int:
	return fight_of(view, view.seat)


## 第 k 场里上面、下面各是谁：[{seat, mirror, side: 是 a（0）还是 b（1）}, …]。自己（所看的座位）在下面，别人的一场 a 在下面，镜像总在上面
static func sides_of(view: Dictionary, k: int) -> Array:
	var fight: Dictionary = view.fights[k]
	var a := {"seat": fight.a, "mirror": false, "side": 0}
	var b := {"seat": fight.b, "mirror": fight.mirror, "side": 1}
	return [a, b] if fight.b == view.seat and not fight.mirror else [b, a]


## 第 k 场双方的阵容，战斗页的 options.lineups：{1: 上面, 2: 下面}
static func lineups_of(view: Dictionary, k: int) -> Dictionary:
	var sides := sides_of(view, k)
	var lineups: Array = view.fights[k].lineups
	return {1: lineups[sides[0].side], 2: lineups[sides[1].side]}


## 第 k 场的结算（对手是第 1 方）
func sim_of(k: int) -> Dictionary:
	var lineups := lineups_of(client.view(), k)
	# 接管了座位之后，同一场可能上下换过来
	if not _sims.has(k) or _sims[k][0] != lineups:
		_sims[k] = [lineups, BattleSim.simulate(lineups[1], lineups[2])]
	return _sims[k][1]


# ---------- 战斗页调的 ----------

func start(battle_: Control) -> void:
	battle = battle_
	client.changed.connect(func(): _stale = true)
	_update(client.view())


## 看第 k 场
func watch(k: int) -> void:
	var view := client.view()
	if view.phase != VersusRun.BATTLE or k < 0 or k >= view.fights.size():
		return
	shown = k
	_update(view)
	VersusProbe.run(battle, "切换", func(): battle.get_node("battle_manager").show_fight(lineups_of(view, k), sim_of(k)))


## 点了一场：不是正在看的就切过去
func _switch(k: int) -> void:
	if k >= 0 and k != shown:
		watch(k)


## 玩家列表，和备战页的一样；盖在战斗页上，这一阶段结束跟着战斗页收掉
func open_players() -> PlayerList:
	var view := client.view()
	var foe := VersusBuild.foe_of(view)
	players = PlayerList.open(battle, view, foe[0], foe[1])
	return players


## 右边那一块要多高（两排卡之间至少留这么多）
func height() -> float:
	var rows := ceili(maxi(client.view().fights.size(), 1) / 2.0)
	return PILL_H + 12 + rows * CHIP[global_var.touch].y + (rows - 1) * GAP + BUTTON_GAP + BUTTON_H


func layout(columns: Dictionary, rows: Dictionary, safe: Dictionary) -> void:
	_place = [columns, rows, safe]
	var touch: bool = global_var.touch
	for k in 2:
		var box := _names[k]
		box.size = box.get_combined_minimum_size()
		box.position = Vector2(safe.left + (BoardLayout.TAG_COLUMN + 16) / 2 + 4, rows[k + 1]) - box.size / 2
		box.position.x = maxf(box.position.x, safe.left + 4)
	rail.place(size, safe)
	var right: float = size.x - safe.right - BuildPage.GEAR_STRIP[touch] - 6
	var chip: Vector2 = CHIP[touch]
	var top := size.y / 2 - height() / 2
	pill.size = Vector2(250, PILL_H)
	pill.position = Vector2(right - pill.size.x, top)
	var order := _order()
	var count := order.size()
	var per_row := mini(count, 2)
	for n in count:
		var button: VersusButton = chips.get(order[n])
		if button == null:
			continue
		button.size = chip
		button.position = Vector2(right - per_row * chip.x - (per_row - 1) * GAP + (n % 2) * (chip.x + GAP), top + PILL_H + 12 + (n / 2) * (chip.y + GAP))
		if touch:
			# 手机上往外扩到 110：第一排往上（倍速那一条不能点），最后一排往下，中间各占一半的空
			var last := n / 2 == (count - 1) / 2  # 下面是那一行按钮
			var up := HitButton.HIT - chip.y if n < 2 else GAP / 2
			var down := BUTTON_GAP / 2 if last else GAP / 2
			button.hit = Rect2(-GAP / 2, -up, chip.x + GAP, chip.y + up + down)


	list_button.size = Vector2.ONE * BUTTON_H
	list_button.position = Vector2(right - BUTTON_H, top + height() - BUTTON_H)
	back_button.size = Vector2(back_button.get_combined_minimum_size().x + 12, BUTTON_H)
	back_button.position = list_button.position - Vector2(back_button.size.x + GAP + 4, 0)
	if touch:  # 往下伸到我方那一排牌为止
		var down := minf(HitButton.HIT - BUTTON_H - BUTTON_GAP / 2, _cards_top() - list_button.position.y - BUTTON_H)
		var side := GAP / 2 + 2
		for button in [list_button, back_button]:
			var left := side if back_button.visible else HitButton.HIT - BUTTON_H - side
			button.hit = Rect2(-left, -BUTTON_GAP / 2, left + button.size.x + side, BUTTON_H + BUTTON_GAP / 2 + down)


## 我方那一排牌的上边
func _cards_top() -> float:
	return _place[1][2] - BoardLayout.card_height(_place[0].scale, GameSettings.compact) / 2


## 演完了：谁扣了多少；返回结果写什么，"" 是照常（自己的一场：胜利、失败、平局）
func show_result(winner: int) -> String:
	var view := client.view()
	for child in damage.get_children():
		damage.remove_child(child)
		child.queue_free()
	if shown < 0 or shown >= view.fights.size():
		return ""
	var fight: Dictionary = view.fights[shown]
	var sides := sides_of(view, shown)
	for side in sides:
		var loss: int = fight.losses[side.side]
		if loss <= 0:
			continue
		var line := VersusLook.row(10)
		line.name = "Loss%d" % side.seat
		line.add_child(VersusLook.who(view.seats[side.seat].name, side.seat, 30, 260, side.mirror))
		line.add_child(UiLabel.make("−%d" % loss, UiStyle.SANS_BOLD, 30, Color("ff8a7a")))
		damage.add_child(line)
	if winner == 3 or view.me >= 0 and shown == own:
		return ""
	return tr("ui.versus.someone_wins") % view.seats[sides[winner - 1].seat].name


# ---------- 跟着状态 ----------

func _process(_delta: float) -> void:
	var view := client.view()
	if battle == null or view.is_empty() or view.phase != VersusRun.BATTLE:
		return
	var now := own_of(view)
	# 接管了座位：换成那个座位自己的一场（原来就在看这一场的话，上下可能换过来）
	if now != own or seat != view.seat or shown >= view.fights.size():
		own = now
		seat = view.seat
		watch(own if own >= 0 else 0)
	_paused.visible = view.paused
	_update(view)
	_sound(view)
	if _stale:
		_stale = false
		if is_instance_valid(players) and not players.is_queued_for_deletion():
			var foe := VersusBuild.foe_of(view)
			players.show_view(view, foe[0], foe[1])


## 自己那一场演完的那一刻，正看着它就响一声
func _sound(view: Dictionary) -> void:
	var was := _was
	_was = view.elapsed
	if own < 0 or shown != own:
		return
	var ends: float = view.fights[own].ends
	if was >= ends or view.elapsed < ends:
		return
	if VersusClock.replay_at(view.elapsed) - VersusClock.replay_at(ends) > battle.get_node("battle_manager").SEEK_GAP:
		return
	var sound := SoundRules.result(result_of(view, own))
	Audio.play(sound[0], 0, sound[1])


## 第 k 场下面那一方的结果（battle_manager 的 winner：2 是赢了、1 是输了、3 是平局）
static func result_of(view: Dictionary, k: int) -> int:
	var fight: Dictionary = view.fights[k]
	if fight.result == "draw":
		return 3
	return 2 if (fight.result == "win") == (sides_of(view, k)[1].side == 0) else 1


## 自己的一场在最前面，别的按房主给的先后
func _order() -> Array:
	var rest := range(client.view().fights.size()).filter(func(k): return k != own)
	return ([own] if own >= 0 else []) + rest


func _update(view: Dictionary) -> void:
	var speed := VersusClock.speed_at(view.elapsed)
	var left := VersusClock.countdown(view.elapsed, view.fights.map(func(f): return f.ends))
	var line := [roundi(speed), floori(view.elapsed), 0] if left == 0 else [0, 0, left]
	if line != _pill_key:
		_pill_key = line
		pill.queue_redraw()
	var ended: Array = view.fights.map(func(f): return view.elapsed >= f.ends)
	var people: Array = view.seats.map(func(s): return [s.name, s.avatar, s.life, s.level, s.alive])
	var key := var_to_str([shown, own, view.seat, ended, people, view.order, view.me])
	if key == _key:
		return
	_key = key
	for k in chips:
		remove_child(chips[k])
		chips[k].queue_free()
	chips = {}
	for k in view.fights.size():
		chips[k] = _chip(view, k, ended[k])
		add_child(chips[k])
	if shown >= 0:
		var sides := sides_of(view, shown)
		for n in 2:
			_fill_name(_names[n], view.seats[sides[n].seat], sides[n])
	back_button.visible = view.me >= 0 and own >= 0 and shown != own
	_show_rail(view, ended)
	if _place:
		layout(_place[0], _place[1], _place[2])


## 玩家的一列：被抄的人只看他自己那一场，打他镜像的那一场的胜负不算他的
func _show_rail(view: Dictionary, ended: Array) -> void:
	var marks := {"idle": true, "on": sides_of(view, shown).map(func(s): return s.seat) if shown >= 0 else [], "wins": [], "loses": []}
	for k in view.fights.size():
		var winner := result_of(view, k) if ended[k] else 3
		if winner == 3:
			continue
		var sides := sides_of(view, k)
		for n in 2:
			if not sides[n].mirror:
				marks["wins" if winner == n + 1 else "loses"].append(sides[n].seat)
	rail.show_rail(view, marks)


func _fill_name(box: VBoxContainer, info: Dictionary, side: Dictionary) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var face := VersusFace.make(info.avatar, FACE[global_var.touch], side.seat, info.life, side.mirror)
	face.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.add_child(face)
	var who := VersusLook.who(info.name, side.seat, 20, NAME_W, side.mirror)
	who.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.add_child(who)
	var line := VersusLook.row(8)
	line.name = "Line"
	line.size_flags_horizontal = SIZE_SHRINK_CENTER
	line.add_child(VersusLook.level_mark(info.level, 42))
	line.add_child(VersusLook.life_label(info.life, 26))
	box.add_child(line)


## 一场的一块：上面那一方 对 下面那一方
func _chip(view: Dictionary, k: int, ended: bool) -> VersusButton:
	var touch: bool = global_var.touch
	var button := VersusButton.new()
	button.name = "Fight%d" % k
	button.diamonds = false
	button.focus_mode = FOCUS_NONE
	button.z_index = 21
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.24, 0.17, 0.05, 0.9) if k == shown else Color(0.016, 0.024, 0.063, 0.86)
		if state == "hover":
			box.bg_color = box.bg_color.lightened(0.1)
		box.border_color = UiStyle.GOLD if k == shown else Color(1, 1, 1, 0.22)
		box.set_border_width_all(3 if k == shown else 2)
		box.set_corner_radius_all(40)
		if k == shown:
			box.shadow_color = Color(1, 0.78, 0.43, 0.5)
			box.shadow_size = 12
		button.add_theme_stylebox_override(state, box)
	button.pressed.connect(_switch.bind(k))
	var line := VersusLook.row(8)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	button.add_child(line)
	var sides := sides_of(view, k)
	var winner := result_of(view, k) if ended else 0
	for n in 2:
		if n:
			var against := UiLabel.make("ui.versus.against", UiStyle.SERIF_HEAVY, 20, Color(1, 1, 1, 0.5))
			against.size_flags_vertical = SIZE_SHRINK_CENTER
			line.add_child(against)
		var info: Dictionary = view.seats[sides[n].seat]
		var face := VersusFace.make(info.avatar, SMALL[touch], sides[n].seat, info.life, sides[n].mirror, winner in [1, 2] and winner != n + 1)
		face.name = "Face%d" % n
		line.add_child(face)
		if winner == n + 1:
			var mark := Control.new()
			mark.name = "Won"
			mark.mouse_filter = MOUSE_FILTER_IGNORE
			mark.draw.connect(func(): VersusLook.draw_won(mark, Vector2.ZERO, 16))
			mark.position = Vector2(SMALL[touch] * (0.1 if n == 0 else 0.9), 0)
			face.add_child(mark)
	return button


## 倍速（×1、×2、×5 和亮到第几格）、阶段过了几分几秒；每一场都演完了只有红色的倒数（颜色同备战倒计时的最后几秒）
func _draw_pill() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.016, 0.024, 0.063, 0.86)
	box.border_color = Color(UiStyle.GOLD, 0.5)
	box.set_border_width_all(2)
	box.set_corner_radius_all(27)
	var left: int = _pill_key[2] if _pill_key else 0
	if left:
		box.border_color = VersusTimer.HOT_LINE
		box.shadow_color = VersusTimer.HOT_GLOW
		box.shadow_size = 12
	pill.draw_style_box(box, Rect2(Vector2.ZERO, pill.size))
	if _pill_key.is_empty():
		return
	var middle := pill.size.y / 2
	if left:
		UiDraw.centered(pill, UiStyle.SANS_BOLD, str(left), Vector2(pill.size.x / 2, middle), 40, VersusTimer.HOT)
		return
	UiDraw.centered(pill, UiStyle.SANS_BOLD, "×%d" % _pill_key[0], Vector2(44, middle), 32, UiStyle.GOLD)
	for n in VersusClock.SPEEDS.size():
		var lit: bool = _pill_key[0] >= VersusClock.SPEEDS[n][1]
		var bar := StyleBoxFlat.new()
		bar.bg_color = UiStyle.GOLD if lit else Color(1, 1, 1, 0.2)
		bar.set_corner_radius_all(4)
		pill.draw_style_box(bar, Rect2(76 + n * 27, middle - 4, 22, 8))
	UiDraw.centered(pill, UiStyle.SANS_BOLD, "%d:%02d" % [_pill_key[1] / 60, _pill_key[1] % 60], Vector2(202, middle), 28, Color.WHITE)
