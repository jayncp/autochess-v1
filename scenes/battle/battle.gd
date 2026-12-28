extends Control
## 战斗界面：上面一排是对方，下面一排是我方，卡牌占满宽度；中间一带左边是交战位标记，
## 中间是状态（开战前"开始战斗"，战斗中阶段名和计数，结束后胜负和按钮），右边是速度和跳过（战斗结束就收起来）。
## 结束时的按钮和奖励由开战的一方给（options.ending：冒险模式的重来、继续、结束这一局，闯关第一次通关的钻石和皮肤），不给就是"返回"；
## 这一页不认冒险、闯关的规则。
## 结果下面的"回放"把这一场从头再播一遍（发 replay，SceneManager 重开一个战斗页面）：不经过开战的一方，结束时的内容用第一次的。
## 右上角齿轮菜单（紧凑模式、返回开战前的页面；菜单打开时回放照常推进）。紧凑模式下两排是紧凑卡。
## 布局按画布大小算；播放逻辑在 battle_manager，这里只管位置和状态的显示。

## 获得皮肤的提示里点了"去图鉴看看"（skin 是第一张）
signal to_book(skin: String)
## 点了"回放"：options 是给重开的战斗页面的选项（这一页的加上算好的结算 sim 和 replay）
signal replay(options: Dictionary)

## 卡牌最大缩放；两排卡离上下边的距离
const MAX_SCALE := 0.93
const EDGE := 22.0
const RIGHT_MARGIN := 30.0
## 两排卡之间的空隙最多这么大：更高的屏幕上两排向中间靠拢，整体上下居中
const MAX_GAP := 420.0
## 状态区的宽（内容更宽时跟着变宽）；结束时的那一块后面的暗底比它上下各多出这么多（上下边渐隐）
const STATUS_WIDTH := 1000.0
const BACKING_PAD := 36.0
## 结束时状态区和暗底盖在卡牌、特效、飘字上面
const ENDING_Z := 20
const TIMING_COLORS := {"pre_battle": Color("33d0e2"), "on_enter": Color("66cc4c"), "on_engage": Color("f0503f")}
## 胜负的字（我方是 2）：渐变的上、中、下三色；胜利金色，失败红色，平局银灰
const RESULT_COLORS := {2: [Color.WHITE, Color(1, 0.914, 0.69), Color(0.851, 0.659, 0.29)],
	1: [Color("fff0ec"), Color("ffb4a4"), Color("d9483a")], 3: [Color.WHITE, Color("dfe4ee"), Color("8e96a8")]}
const HEART := preload("res://assets/ui/adventure/life_full.png")
const DIAMOND := preload("res://assets/ui/adventure/diamond.png")
const REPLAY_ICON := preload("res://assets/ui/icons/replay.png")
## "回放"的高（PC、手机；手机上点击范围 110）
const REPLAY_H := {false: 54.0, true: 66.0}

## 结束时的按钮的高（PC、手机）
const BUTTON_H := {false: 86.0, true: HitButton.PHONE_PRIMARY}

## 开战的一方给的选项（SceneManager 在加进场景树之前设好）：
## - lineups：双方的阵容 {1: 对手, 2: 我方}（BattleSim 的格式，可以带加成的标签），一定要给；
## - sim：算好的结算（BattleSim.simulate 的结果，对手是第 1 方），不给就按 lineups 现算；
## - ending：Callable(winner) -> 结束时放什么 {mark: 结果上面的图标（assets/ui/adventure/ 的名字）, reward: 原因后面的卡包,
##   reward_art: 卡包以外的奖励的图（精英的奖励：事件的图标；有它时不用卡包的卡图）, reward_gold: 卡包后面的金币（0 是没有）,
##   reward_lost: 卡包和金币灰掉、卡包划掉（没赢拿不到）,
##   hint: 标了 hinted 的那几个按钮上面的一句（冒险模式还能重来几次）,
##   buttons: [{text, icon, style（primary 金色、plain、danger 红色）, note: 按钮里的一句说明,
##   life: 按钮上的生命变化（−1 画"♥ −1"）, gold: 按钮上给的金币（7 画金币和"+7"）, confirm: {title, ok, emblem}（点了先确认一次）,
##   disabled: 灰着、点不动,
##   hinted: 归在 hint 下面（这几个排在最前面）, on_press}],
##   diamonds: 原因后面"钻石 +N"（闯关第一次通关；0 是没有）, skins: 新拿到的皮肤（弹获得皮肤的提示，"去图鉴看看"发 to_book）}。
##   点了按钮先执行 on_press，再回到开战前的页面。不给按钮就是"返回"；
## - menu_back：齿轮菜单里"返回"那一项换成什么（见 open_menu）；
## - replay：回放时才有（开战的一方不给，点"回放"时这一页加上）：{ending: 第一次结束时放的内容, speed: 接着用的速度}。
##   打开就直接播；结束时不再调 ending（闯关的通关、钻石、皮肤都在那里面，只算一次）、不再弹获得皮肤的提示；
## - versus：多人的战斗 {clock: Callable() -> 阶段的第几秒, menu: Callable(这一页) -> GameMenu（可以没有：齿轮菜单由开战的一方打开）}：
##   倍速和演到哪都由钟定，没有速度、跳过、回放（battle_manager 的"多人模式"）。waiting: Callable() -> 别的战斗还在打（可以没有）：
##   演完时还在打，结果下面多一行"等其他战斗结束"，都打完了那一行收掉。
##   head: VersusBattle（可以没有）：双方的头像和名字（换掉"对方 / 我方"的旗帜）、右边这一轮的几场，换成看另一场也是它
var options := {}
var card_scale := 0.6
## 紧凑模式（GameSettings.compact，布局时读）
var compact := false
## 两排卡之间的空隙（像素），卡牌出列、对撞的距离按它算
var row_gap := 300.0

var _columns: Dictionary
var _rows := {1: 0.0, 2: 0.0}  # 两排卡的中心 y
var _enemy_tag := SideTag.new(tr("ui.board.enemy"), true)
var _ally_tag := SideTag.new(tr("ui.board.ally"), false)
var _peek := CardPeek.new()
## 结束时：结果上面的图标、原因后面的卡包和金币、钻石（和原因排在一行）、开战的一方给的按钮
var _mark := TextureRect.new()
var _replay := UiButton.make("ui.battle.replay", &"SmallButton")
## 结束时放的内容（ending 给的，回放时是第一次的）
var _ending := {}
var _sub_row := HBoxContainer.new()
var _reward := TextureRect.new()
var _gold := HBoxContainer.new()
var _diamonds := HBoxContainer.new()
var _buttons := HBoxContainer.new()
## 多人：双方是谁、右边的几场（options.versus.head）；没有是 null
var _head: VersusBattle
## 多人：结果下面的"等其他战斗结束"
var _waiting := HBoxContainer.new()
## 结束时的那一块后面的暗底（整个宽度，上下边渐隐）；结束前不显示
var _backing := TextureRect.new()

@onready var _manager = $battle_manager


func _ready() -> void:
	set_process(false)
	add_child(_enemy_tag)
	add_child(_ally_tag)
	move_child(_enemy_tag, $cards.get_index())
	move_child(_ally_tag, $cards.get_index())
	add_child(_peek)
	$cards.peek = _peek
	_build_ending()
	_build_backing()
	_head = options.get("versus", {}).get("head")
	if _head:
		for tag in [_enemy_tag, _ally_tag]:
			tag.visible = false
		add_child(_head)
		%StatusBox.add_child(_head.damage)
		%StatusBox.move_child(_head.damage, _waiting.get_index())
	GameMenu.add_gear(self, open_menu)
	resized.connect(_layout)
	# 状态区的内容换了（开战前、战斗中、结束），按新的高度重新放在正中
	%StatusBox.minimum_size_changed.connect(_place_status)
	_layout()
	if options.has("replay"):
		_manager._on_start_battle_pressed_battle()
	elif options.has("versus"):
		$Controls.visible = false
		if _head:
			_head.start(self)
		_manager.start_versus()
	else:
		show_ready()


## 只在"等其他战斗结束"那一行出来之后才走：别的战斗都打完了就看不见它（地方留着，结果不跳）
func _process(_delta: float) -> void:
	if not options.versus.waiting.call():
		_waiting.modulate.a = 0.0
		set_process(false)


## 齿轮菜单：继续、设置（紧凑模式在设置里，关掉时按新的值重新布局）、退出回开战前的页面
## （开战的一方可以换成别的：options.menu_back 是 [翻译 key, 图标, 点了做什么]，冒险模式是"保存并退出"）
func open_menu() -> GameMenu:
	if options.get("versus", {}).has("menu"):
		var versus_menu: GameMenu = options.versus.menu.call(self)
		versus_menu.settings_closed.connect(_layout)
		return versus_menu
	var back: Array = options.get("menu_back", [])
	var menu := GameMenu.open(self, back[0] if back else "ui.game_menu.exit", back[1] if back else GameMenu.BACK)
	menu.back_pressed.connect(back[2] if back else func(): _manager.back_to_last_scene.emit())
	menu.settings_closed.connect(_layout)
	return menu


## 第 side 方第 n 个位置的中心
func slot_position(side: int, n: int) -> Vector2:
	return Vector2(_columns.center.call(n), _rows[side])


## 卡牌的缩放受宽度和高度限制：两排之间至少留出中间那一带平常要的高度（_band_height），放不下就把卡牌缩小
func _layout() -> void:
	# 右边给右上角的齿轮让出地方；齿轮和左列的旗帜在安全区里面
	var safe := SafeArea.margins(get_viewport())
	compact = GameSettings.compact
	var fit := (size.y - 2 * EDGE - _band_height()) / 2 / BoardLayout.card_height(1, compact)
	var names := 16.0 if _head else 0.0  # 多人的头像比旗帜宽
	var strip := RIGHT_MARGIN + GameMenu.GEAR_SIZE + 10
	if _head:  # 齿轮下面是玩家的一列
		strip = maxf(strip, BuildPage.GEAR_STRIP[global_var.touch])
	_columns = BoardLayout.columns(safe.left + BoardLayout.TAG_COLUMN + names, size.x - safe.right - strip,
		minf(MAX_SCALE, fit))
	card_scale = _columns.scale
	var height := BoardLayout.card_height(card_scale, compact)
	row_gap = minf(MAX_GAP, size.y - 2 * EDGE - 2 * height)
	var top := (size.y - 2 * height - row_gap) / 2
	_rows = {1: top + height / 2, 2: size.y - top - height / 2}
	var middle := size.y / 2
	var tag_x: float = safe.left + (BoardLayout.TAG_COLUMN - SideTag.WIDTH) / 2 + 8
	_enemy_tag.position = Vector2(tag_x, _rows[1] - _enemy_tag.size.y / 2)
	_ally_tag.position = Vector2(tag_x, _rows[2] - _ally_tag.size.y / 2)
	_center($ClashMark, Vector2(_columns.center.call(0), middle))
	_place_status()
	if _head:
		_head.layout(_columns, _rows, safe)
	var controls: Control = $Controls
	controls.size = controls.get_combined_minimum_size()
	controls.position = Vector2(_columns.right - controls.size.x, middle - controls.size.y / 2)
	_manager.relayout()


## 中间那一带平常要的高度（按实际量）："开始战斗"、阶段名加一行计数、交战位的标记，取大的。
## 结束时的那一块比它高，不为它缩小卡牌（盖在卡牌上面，后面垫一层暗底）
func _band_height() -> float:
	var phase: float = %Phase.get_combined_minimum_size().y + %StatusBox.get_theme_constant("separation") + %Sub.get_combined_minimum_size().y
	var right := _head.height() if _head else 0.0
	return maxf(maxf(%StartButton.get_combined_minimum_size().y, phase), maxf($ClashMark.get_combined_minimum_size().y, right))


## 状态区：按现在显示的内容的高度放在页面正中（内容比两排之间高时往上下伸）；结束时后面的暗底跟着它
func _place_status() -> void:
	var status: Control = $Status
	var need: Vector2 = %StatusBox.get_combined_minimum_size()
	var content := need.y
	# 四个按钮（首领没赢）比平常的宽：不跟着变宽的话整块会偏右
	status.size = Vector2(maxf(STATUS_WIDTH, need.x), maxf(row_gap, content))
	status.position = size / 2 - status.size / 2
	_backing.size = Vector2(size.x, content + 2 * BACKING_PAD)
	_backing.position = Vector2(0, size.y / 2 - _backing.size.y / 2)
	# 只在多出来的上下两条里渐隐，这一块后面整个是暗的
	var fade := BACKING_PAD / _backing.size.y
	_backing.texture.gradient.offsets = PackedFloat32Array([0, fade, 1 - fade, 1])


func _center(control: Control, center: Vector2) -> void:
	control.size = control.get_combined_minimum_size()
	control.position = center - control.size / 2


# ---------- 状态 ----------

## 开战前："开始战斗"
func show_ready() -> void:
	_show_only([%StartButton])
	_set_controls(true, false)


## 战斗中：阶段名（时机图标加名称）；下面一行是计数，空字符串表示没有
func show_phase(timing: String, sub: String) -> void:
	if _backing.visible:
		_clear_result()
	var color: Color = TIMING_COLORS[timing]
	%PhaseIcon.texture = CardArt.cached_texture("res://assets/ui/icons/%s.png" % timing)
	%PhaseIcon.modulate = color
	%PhaseLabel.text = tr("timing." + timing)
	%PhaseLabel.add_theme_color_override("font_shadow_color", Color(color, 0.6))
	show_note(sub)
	_set_controls(true, true)


## 收起结果（多人从打完的一场切到还在打的）
func _clear_result() -> void:
	_backing.visible = false
	_backing.z_index = 0
	$Status.z_index = 0
	_waiting.modulate.a = 1.0
	set_process(false)


## 只改下面一行（比如"双方僵持"）
func show_note(sub: String) -> void:
	%Sub.text = sub
	_show_only([%Phase, %Sub] if sub else [%Phase])


## 结束：胜利、失败或平局（我方是下面一排；金、红、银灰），回放，原因，按钮（开战的一方给的，不给是"返回"）；速度和跳过收起来
func show_result(winner: int, sub: String) -> void:
	%Result.text = tr({1: "ui.battle.lose", 2: "ui.battle.win", 3: "ui.battle.draw"}[winner])
	var colors: Array = RESULT_COLORS[winner]
	if _head:
		var title := _head.show_result(winner)  # 别人的一场：谁赢了
		if title:
			%Result.text = title
			colors = RESULT_COLORS[2]
		%Result.add_theme_font_size_override("font_size", 64 if title else 92)
	for i in 3:
		%Result.material.set_shader_parameter(["top_color", "mid_color", "bottom_color"][i], colors[i])
	%Sub.text = sub
	$Controls.visible = false
	var replayed := options.has("replay")
	if replayed:
		_ending = options.replay.ending
	elif options.get("ending") is Callable:
		_ending = options.ending.call(winner)
	var ending := _ending
	var shown: Array = [%Result, %ResultRule, _head.damage if _head else %Sub] if options.has("versus") else [%Result, %ResultRule, _replay, %Sub]
	_waiting.modulate.a = 1.0
	set_process(false)
	if options.get("versus", {}).has("waiting") and options.versus.waiting.call():
		shown.append(_waiting)
		set_process(true)
	if ending.get("mark", ""):
		_mark.texture = load("res://assets/ui/adventure/%s.png" % ending.mark)
		shown.append(_mark)
	_reward.visible = ending.get("reward", "") != ""
	if _reward.visible:
		_reward.texture = ending.reward_art if ending.get("reward_art") else CardArt.item_art(ending.reward)
		_reward.set_meta("lost", ending.get("reward_lost", false))
		_reward.modulate = Color(0.55, 0.55, 0.6, 0.8) if ending.get("reward_lost", false) else Color.WHITE
		_reward.queue_redraw()
		_reward.get_child(0).queue_redraw()
	for child in _gold.get_children():
		child.queue_free()
	_gold.visible = _reward.visible and ending.get("reward_gold", 0) > 0
	if _gold.visible:
		_gold.add_child(Coin.tag(ending.reward_gold, 14, 30, ending.get("reward_lost", false)))
	_diamonds.visible = ending.get("diamonds", 0) > 0
	if _diamonds.visible:
		_diamonds.get_node("Amount").text = "+%d" % ending.diamonds
	if ending.has("buttons"):
		_fill_buttons(ending.buttons, ending.get("hint", ""))
		shown.append(_buttons)
	else:
		shown.append(%BackButton)
	_show_only(shown)
	_set_controls(false, false)
	# 结束时的那一块比两排之间高：盖在卡牌上面，后面垫一层暗底
	_backing.visible = true
	_backing.z_index = ENDING_Z
	$Status.z_index = ENDING_Z
	_layout()
	var skins: Array = ending.get("skins", [])
	if skins and not replayed:
		SkinGain.open(self, skins).to_book.connect(func(): to_book.emit(skins[0]))


func _show_only(nodes: Array) -> void:
	for child in %StatusBox.get_children():
		child.visible = child in nodes or (child == _sub_row and %Sub in nodes)
	_place_status()


## 播完了、结果还没出来（等音乐停）：速度和跳过不能按
func lock_controls() -> void:
	_set_controls(false, false)


func _set_controls(speed: bool, skip: bool) -> void:
	%SpeedButton.disabled = not speed
	%SkipButton.disabled = not skip


# ---------- 结束时的按钮 ----------

## 结束时的那一块后面的暗底：整个宽度，这一块后面整个是暗的，上下多出来的 BACKING_PAD 渐隐（_place_status 按高度改渐隐的位置），
## 放在状态区下面
func _build_backing() -> void:
	var gradient := Gradient.new()
	var dark := Color(0.016, 0.02, 0.05, 0.86)
	gradient.offsets = PackedFloat32Array([0, 0.1, 0.9, 1])
	gradient.colors = PackedColorArray([Color(dark, 0), dark, dark, Color(dark, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 4
	texture.height = 64
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	_backing.name = "Backing"
	_backing.texture = texture
	_backing.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backing.stretch_mode = TextureRect.STRETCH_SCALE
	_backing.mouse_filter = MOUSE_FILTER_IGNORE
	_backing.visible = false
	add_child(_backing)
	move_child(_backing, $Status.get_index())


## 回放：同一份结算从头再播，速度接着用现在的。只在这一页和重开的那一页之间，开战的一方不知道
func _on_replay_pressed() -> void:
	replay.emit(options.merged({"sim": _manager.result(), "replay": {"ending": _ending, "speed": _manager.battle_speed}}, true))


## 状态区里加上结果上面的图标、结果下面的"回放"、原因后面的卡包、按钮的一行
func _build_ending() -> void:
	var box: VBoxContainer = %StatusBox
	_mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mark.custom_minimum_size = Vector2(72, 72)
	_mark.size_flags_horizontal = SIZE_SHRINK_CENTER
	_mark.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(_mark)
	box.move_child(_mark, %Result.get_index())
	_replay.name = "Replay"
	_replay.icon = REPLAY_ICON
	_replay.add_theme_constant_override("icon_max_width", 30)
	_replay.add_theme_constant_override("h_separation", 10)
	_replay.custom_minimum_size = Vector2(150, REPLAY_H[global_var.touch])
	_replay.size_flags_horizontal = SIZE_SHRINK_CENTER
	_replay.touch_hit = true
	_replay.focus_mode = FOCUS_NONE
	_replay.visible = false
	_replay.pressed.connect(_on_replay_pressed)
	box.add_child(_replay)
	box.move_child(_replay, %ResultRule.get_index() + 1)
	_sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_sub_row.add_theme_constant_override("separation", 20)
	_sub_row.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(_sub_row)
	box.move_child(_sub_row, %Sub.get_index())
	%Sub.reparent(_sub_row)
	_reward.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reward.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reward.custom_minimum_size = Vector2(48, 48)
	_reward.mouse_filter = MOUSE_FILTER_IGNORE
	_reward.visible = false
	_reward.draw.connect(_draw_reward)
	# 卡包后面的光（赢到的）：先画在卡包下面的一层
	_reward.show_behind_parent = false
	var glow := Control.new()
	glow.mouse_filter = MOUSE_FILTER_IGNORE
	glow.show_behind_parent = true
	glow.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	glow.draw.connect(func():
		if not _reward.get_meta("lost", false):
			var r := glow.size
			for i in 4:
				glow.draw_circle(r / 2, r.x * (0.7 - i * 0.12), Color(1, 0.84, 0.47, 0.1 + i * 0.05)))
	_reward.add_child(glow)
	_sub_row.add_child(_reward)
	_gold.mouse_filter = MOUSE_FILTER_IGNORE
	_gold.visible = false
	_sub_row.add_child(_gold)
	# 钻石：图标加"+N"
	_waiting.name = "Waiting"
	_waiting.alignment = BoxContainer.ALIGNMENT_CENTER
	_waiting.add_theme_constant_override("separation", 12)
	_waiting.mouse_filter = MOUSE_FILTER_IGNORE
	_waiting.visible = false
	var glass := TextureRect.new()
	glass.texture = CardArt.cached_texture("res://assets/ui/icons/pre_battle.png")
	glass.modulate = Color("ffe3a3")
	glass.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glass.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glass.custom_minimum_size = Vector2(28, 28)
	glass.mouse_filter = MOUSE_FILTER_IGNORE
	_waiting.add_child(glass)
	_waiting.add_child(UiLabel.make("ui.versus.wait_fights", UiStyle.SANS_BOLD, 26, Color(1, 0.94, 0.84, 0.75)))
	box.add_child(_waiting)
	box.move_child(_waiting, _sub_row.get_index() + 1)
	_diamonds.name = "Diamonds"
	_diamonds.add_theme_constant_override("separation", 6)
	_diamonds.mouse_filter = MOUSE_FILTER_IGNORE
	_diamonds.visible = false
	var gem := TextureRect.new()
	gem.texture = DIAMOND
	gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gem.custom_minimum_size = Vector2(40, 40)
	gem.size_flags_vertical = SIZE_SHRINK_CENTER
	gem.mouse_filter = MOUSE_FILTER_IGNORE
	_diamonds.add_child(gem)
	var amount := UiLabel.make("", UiStyle.SANS_BOLD, 32, Color.WHITE)
	amount.name = "Amount"
	amount.size_flags_vertical = SIZE_SHRINK_CENTER
	amount.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	amount.add_theme_constant_override("outline_size", 6)
	_diamonds.add_child(amount)
	_sub_row.add_child(_diamonds)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 48)
	_buttons.mouse_filter = MOUSE_FILTER_IGNORE
	_buttons.visible = false
	box.add_child(_buttons)


## 赢到的卡包后面一圈光；没拿到（平局）的划一道红线
func _draw_reward() -> void:
	var r := _reward.size
	if _reward.get_meta("lost", false):
		_reward.draw_line(Vector2(r.x * 0.1, r.y * 0.85), Vector2(r.x * 0.9, r.y * 0.15), Color.BLACK, 6)
		_reward.draw_line(Vector2(r.x * 0.1, r.y * 0.85), Vector2(r.x * 0.9, r.y * 0.15), Color("ff6a55"), 3)


## 结束时的按钮（按先后，归在 hint 下面的也在里面）
func ending_buttons() -> Array:
	return _buttons.find_children("*", "Button", true, false)


## 按钮排一行；有 hint 时，标了 hinted 的几个（排在最前面）归成一组，上面一句 hint，别的按钮和它们的底边对齐
func _fill_buttons(specs: Array, hint := "") -> void:
	for child in _buttons.get_children():
		_buttons.remove_child(child)
		child.queue_free()
	var touch: bool = global_var.touch
	# 三个以上按钮（两种重来和继续 / 结束这一局）时排得紧一点
	var gap := 48 if specs.size() < 3 else 28
	_buttons.add_theme_constant_override("separation", gap)
	var group := _buttons
	if hint:
		var column := VBoxContainer.new()
		column.name = "Hinted"
		column.mouse_filter = MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 8)
		var label := UiLabel.make(hint, UiStyle.SANS_BOLD, 24, Color(1, 0.84, 0.47, 0.9))
		label.name = "Hint"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
		group = HBoxContainer.new()
		group.mouse_filter = MOUSE_FILTER_IGNORE
		group.add_theme_constant_override("separation", gap)
		column.add_child(group)
		_buttons.add_child(column)
	for spec in specs:
		var style: StringName = {"primary": &"PrimaryButton", "danger": &"DangerButton"}.get(spec.get("style", "plain"), &"")
		var button := UiButton.make("", style, Vector2(300, BUTTON_H[touch]))
		button.name = String(spec.get("name", spec.text.get_slice(".", 2).capitalize().replace(" ", "")))
		button.touch_hit = true
		button.focus_mode = FOCUS_NONE
		button.disabled = spec.get("disabled", false)
		var content := VBoxContainer.new()
		content.mouse_filter = MOUSE_FILTER_IGNORE
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.add_theme_constant_override("separation", 0)
		content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var line := HBoxContainer.new()
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 10)
		if spec.get("icon"):
			line.add_child(_icon(spec.icon, 30, button))
		var label := Label.new()
		label.text = spec.text
		label.add_theme_font_override("font", UiStyle.SERIF_HEAVY)
		label.add_theme_font_size_override("font_size", 34)
		label.add_theme_color_override("font_color", button.get_theme_color("font_color"))
		label.mouse_filter = MOUSE_FILTER_IGNORE
		line.add_child(label)
		if spec.get("life", 0) != 0:
			line.add_child(_icon(HEART, 34, null))
			var change := Label.new()
			change.text = "−%d" % -spec.life if spec.life < 0 else "+%d" % spec.life
			change.add_theme_font_override("font", UiStyle.SANS_BOLD)
			change.add_theme_font_size_override("font_size", 30)
			change.add_theme_color_override("font_color", Color("ff6a6a"))
			change.mouse_filter = MOUSE_FILTER_IGNORE
			line.add_child(change)
		if spec.get("gold", 0) > 0:
			line.add_child(Coin.tag(spec.gold, 13, 30, false, true))
		content.add_child(line)
		if spec.get("note", ""):
			var note := Label.new()
			note.text = spec.note
			note.add_theme_font_override("font", UiStyle.SANS_MEDIUM)
			note.add_theme_font_size_override("font_size", 18)
			note.add_theme_color_override("font_color", Color(1, 0.94, 0.84, 0.75))
			note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			note.mouse_filter = MOUSE_FILTER_IGNORE
			content.add_child(note)
		if button.disabled:
			content.modulate = Color(1, 1, 1, 0.4)
		button.add_child(content)
		button.pressed.connect(_press_ending.bind(spec))
		button.size_flags_vertical = SIZE_SHRINK_END
		(group if spec.get("hinted", false) else _buttons).add_child(button)


## 一个按钮被点了：要确认的先确认一次（不放叉），再执行，回到开战前的页面
func _press_ending(spec: Dictionary) -> void:
	var confirm: Dictionary = spec.get("confirm", {})
	if confirm:
		var dialog := Dialog.confirm(self, tr(confirm.title), "", confirm.ok, true, confirm.get("emblem"))
		if not await dialog.closed:
			return
	spec.on_press.call()
	_manager.back_to_last_scene.emit()


func _icon(texture: Texture2D, size_: float, tint_from: Button) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * size_
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	if tint_from:
		icon.modulate = tint_from.get_theme_color("font_color")
	return icon


func set_speed_text(speed: float) -> void:
	%SpeedButton.text = tr("ui.battle.speed") % str(speed).trim_suffix(".0")
