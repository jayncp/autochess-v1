class_name VersusBuild
extends BuildPage
## 多人的备战页面（docs/design/ui.md 6.12，样稿 mockups/versus/build_*、watch_*）：三条横带、商店、拖放这些在 BuildPage，
## 这里是多人自己的：右下一列（VersusColumn：这一回合的对手、玩家列表、倒计时、准备；观战时是切换看谁），左下角的牌子（VersusPlaque），
## 收起商店后的对方一排（VersusStrip），玩家列表（PlayerList），选天赋的层（带着倒计时），拍卖时的等待，暂停的牌子。
## 只认 VersusClient：别人的信息、倒计时、牌库还剩几张都从 client.view()、seconds() 读，自己的状态是 client.state。
##
## 操作（act）走 client.act：
## - 能预演的马上有结果，同冒险一样演；
## - 要等房主的（返回 WAIT）记进 _waits，点的那个东西上面转一个圈（WaitMark），结果在 replied 里来了再接着做 then；
##   等着的时候别的操作先不收（busy）：格子里的牌可能就要换了，这时点的不一定是他想点的那张。准备、取消准备不改状态，不挡别的。
##
## 重画：client 的信号（changed 一秒可能来十来次）只记下"变了"，到这一帧的 _process 里合起来画一次（_update）：
## 自己的状态对象换了（client.state 不是上次画的那个：被校正、换回合、别的座位的视角）才整页按状态重画，正拖着的牌先放开；
## 不然只更新别人那几处（_show_others：对手、玩家列表、牌库还剩几张），没变的部件自己不重建。
## 房主那边自己发生的事（回合开始、结算、到点替选的）在通知里，跟着状态晚一点到，也攒到这一帧，按它放声音、飞牌。

const DING_FROM := 5

var client: VersusClient
## 房间管理（只有房主有）打开它；空的是没有这一项
var open_rooms := Callable()
## 退出房间（VersusFlow 接：房主先确认）
signal leave_room

## 上次画的 client.view()
var view := {}
var column := VersusColumn.new()
var foe_strip := VersusStrip.new()
var talent_layer: TalentLayer
var players: PlayerList
var own_detail: PlayerDetail
## 选天赋的层上的倒计时（页面的那个被压暗了）
var _layer_timer: VersusTimer
## 上次画的状态对象
var _drawn: RunState
var _stale := false
## 通知里带来的、还没演的事：每条通知一组
var _news: Array = []
## 在等房主的操作：第几个请求 -> {op, source, then, mark}
var _waits := {}
## 正在播选中天赋的动画：这时不关那一层
var _choosing := false
var _last_second := -1
var _frame := Panel.new()
var _auction := AuctionWait.new()
var _paused := PanelContainer.new()


func _init() -> void:
	plaque = VersusPlaque.new()
	side = column
	strip = foe_strip


func _get_state() -> RunState:
	return client.state


func readonly() -> bool:
	return view.get("me", -1) < 0


func busy() -> bool:
	return view.phase != VersusRun.BUILD or view.paused or _waits.values().any(func(w): return w.op != "ready")


func _strip_room() -> float:
	return VersusStrip.TOP_ROOM


func _ready() -> void:
	view = client.view()
	_drawn = client.state
	foe_strip.name = "FoeStrip"
	foe_strip.page = self
	foe_strip.peek = peek
	foe_strip.pressed.connect(open_foe)
	column.foe.pressed.connect(open_foe)
	column.list_button.pressed.connect(open_players)
	column.sort_button.pressed.connect(func(): act("sort_hand", [], column.sort_button))
	column.main_button.pressed.connect(_on_main_pressed)
	column.watch.connect(func(i: int): client.ask("watch", [i]))
	plaque.pressed.connect(open_self)
	_build()
	_auction.visible = false
	add_child(_auction)
	_build_paused()
	_frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_frame.z_index = 50
	add_child(_frame)
	move_child(get_node("Gear"), -1)
	client.changed.connect(_on_changed)
	client.replied.connect(_on_replied)
	client.noticed.connect(_on_noticed)
	_layout()
	refresh()
	_open_talent.call_deferred()


## 齿轮菜单：继续、设置、退出房间；房主多一项"房间管理"
func open_menu() -> GameMenu:
	var menu := GameMenu.open(self, "ui.versus.leave", preload("res://assets/ui/icons/home.png"))
	if open_rooms.is_valid():
		menu.add_item("ui.versus.manage", VersusLook.icon("users"), open_rooms)
	menu.back_pressed.connect(func(): leave_room.emit())
	menu.settings_closed.connect(_layout)
	return menu


# ---------- 对手 ----------

## 看的这个座位这一回合打谁：[座位号（没有是 -1）, 是不是镜像]。打镜像的人在 mirror 里，被抄的人照常在 pairs 里
static func foe_of(view_: Dictionary) -> Array:
	var pairing: Dictionary = view_.get("pairing", {})
	var seat: int = view_.seat
	if pairing.get("mirror", []) and pairing.mirror[0] == seat:
		return [pairing.mirror[1], true]
	for pair in pairing.get("pairs", []):
		if seat in pair:
			return [pair[1] if pair[0] == seat else pair[0], false]
	return [-1, false]


## 玩家列表；已经开着就是它
func open_players() -> PlayerList:
	if not is_instance_valid(players) or players.is_queued_for_deletion():
		var foe := foe_of(view)
		players = PlayerList.open(self, view, foe[0], foe[1])
	return players


## 这一回合的对手的细看（开在玩家列表上）
func open_foe() -> void:
	var foe: int = foe_of(view)[0]
	if foe >= 0:
		open_players().open_detail(foe)


## 所看的这个座位自己的细看（点左下角的牌子）：天赋和说明在里面
func open_self() -> PlayerDetail:
	var foe := foe_of(view)
	own_detail = PlayerDetail.open(self, view, view.seat, foe[0], foe[1])
	return own_detail


# ---------- 操作 ----------

func _perform(op: String, args: Array) -> RunState.Outcome:
	if readonly():
		return RunState.Outcome.new("out")
	if busy():
		return RunState.Outcome.new("busy")
	return client.act(op, args)


func _finish_act(out: RunState.Outcome, source: CanvasItem, then: Callable) -> void:
	if out.reason == VersusClient.WAIT:
		_wait_for(client.last_seq, "", source, then)
	else:
		super(out, source, then)


## 第 seq 个请求在等房主：source 上转一个圈
func _wait_for(seq: int, op: String, source: CanvasItem, then: Callable) -> void:
	_waits[seq] = {"op": op, "source": source, "then": then, "mark": WaitMark.put(source) if is_instance_valid(source) else null}


func _on_replied(seq: int, _op: String, reason: String, events: Array) -> void:
	if not _waits.has(seq):
		return
	var wait: Dictionary = _waits[seq]
	_waits.erase(seq)
	if is_instance_valid(wait.mark):
		wait.mark.queue_free()
	if reason == VersusClient.LOST:
		_stale = true
		return
	# 状态已经是做完之后的了：先接上画的是哪个，别处读的 view 也换成新的
	view = client.view()
	_drawn = client.state
	super._finish_act(RunState.Outcome.new(reason, events), wait.source if is_instance_valid(wait.source) else null, wait.then)


## 准备、取消准备；有天赋没选时是打开选天赋的层
func _on_main_pressed() -> void:
	if state.talent_offer():
		_open_talent()
		return
	if readonly() or busy():
		return
	var out := client.act("ready", [not view.seats[view.me].ready])
	if out.reason == VersusClient.WAIT:
		_wait_for(client.last_seq, "ready", column.main_button, func(done: RunState.Outcome):
			if not done.ok():
				UiDraw.shake(column.main_button))


# ---------- 重画 ----------

func _on_changed() -> void:
	_stale = true


## 通知：自己这个座位发生的事（回合开始、到点替选的、拍到的牌、结算）攒着，跟这一帧的重画一起演
func _on_noticed(notice: Dictionary) -> void:
	if notice.get("seat", -1) == client.view().get("seat", -2) and notice.has("events"):
		_news.append(notice.events)
		_stale = true


func _process(_delta: float) -> void:
	if _stale:
		_update()
	_tick()


## 把攒着的变化画出来
func _update() -> void:
	_stale = false
	var news := _news
	_news = []
	view = client.view()
	if client.state != _drawn:
		_drawn = client.state
		board.let_go()
		for events in news:
			_play_sounds(events)
		refresh(news.reduce(func(all, events): return all + events, []))
		_open_talent()
		return
	for events in news:
		_play_sounds(events)
		board.play_effects(events)
	_show_others()


## 按状态重画整页
func refresh(events: Array = []) -> void:
	view = client.view()
	_drawn = client.state
	_show_offers()
	if _talent_open() and not _choosing:
		if state.talent_offer().is_empty():
			talent_layer.queue_free()
		else:
			talent_layer.show_state(state, events)
	_show_board(events)
	_show_others()
	_fly_extras(events)


## 别人的、和阶段有关的：对手、玩家列表、牌子、牌库还剩几张、主按钮。都是没变就不重建
func _show_others() -> void:
	var foe := foe_of(view)
	var info: Dictionary = view.seats[foe[0]] if foe[0] >= 0 else {}
	plaque.show_info(_plaque_info())
	var hide := strip.visible
	if column.hide_foe != hide:
		column.hide_foe = hide
		column.relayout()
	var was := column.watching
	column.show_view(view, foe[0], foe[1], state.waiting())
	if column.watching != was:
		column.relayout()
	foe_strip.show_foe(foe[0], info, foe[1], view.frozen)
	board.show_stock()
	for panel in [players, own_detail]:
		if is_instance_valid(panel) and not panel.is_queued_for_deletion():
			panel.show_view(view, foe[0], foe[1])
	_auction.visible = view.phase in [VersusRun.AUCTION, VersusRun.RESULT]
	_paused.visible = view.paused
	_frame.visible = readonly()
	if readonly():
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.border_color = UiStyle.SEATS[view.seat]
		box.set_border_width_all(5)
		_frame.add_theme_stylebox_override("panel", box)


func _plaque_info() -> Dictionary:
	var info: Dictionary = view.seats[view.seat]
	var rules: Dictionary = state.config.versus
	var turns: Array = rules.talent_turns
	var auctions: Array = rules.auctions.map(func(a): return a.turn)
	var seats := turns.map(func(_t): return "")
	var extras := []
	for entry in state.talents:
		var stage := int(entry.stage)
		if RunState.picked_talent(entry) and stage >= 1 and stage <= seats.size():
			seats[stage - 1] = entry.id
		else:
			extras.append(entry.id)
	return {"turn": view.turn, "seat": view.seat, "avatar": info.avatar, "life": info.life, "talent_rounds": turns, "seats": seats, "extras": extras,
		"marks": range(view.turn, view.turn + RunPlaque.AHEAD).map(func(r): return ["talent" if r in turns else ("event" if r in auctions else ""), false])}


func _set_fold(on: bool) -> void:
	super(on)
	_stale = true


func _layout() -> void:
	column.hide_foe = shop_frame.collapsed and GameSettings.collapsed_view == "foe"
	super()
	if is_node_ready() and view:
		_show_others()


# ---------- 倒计时 ----------

## 倒计时每帧走；备战的最后几秒每秒响一下（音高不变）
func _tick() -> void:
	var left: float = view.total - client.seconds()
	var hot: bool = view.phase == VersusRun.BUILD and left <= float(state.config.versus.freeze) + 0.001
	for timer in [column.timer, _layer_timer if _talent_open() else null, _auction.timer if _auction.visible else null]:
		if timer:
			timer.show_time(left, view.total, hot)
	var second := column.timer.shown()
	if second == _last_second:
		return
	_last_second = second
	if hot and not view.paused and second > 0 and second <= DING_FROM:
		Audio.play(SoundRules.COUNTDOWN)


# ---------- 选天赋 ----------

func _talent_open() -> bool:
	return is_instance_valid(talent_layer) and not talent_layer.is_queued_for_deletion()


## 选天赋的层：摆出来时自动打开，收起之后点主按钮再打开；上面另放一个倒计时，位置和页面的一样
func _open_talent() -> void:
	if _talent_open() or readonly() or not is_visible_in_tree() or view.phase != VersusRun.BUILD or state.talent_offer().is_empty():
		return
	talent_layer = TalentLayer.open(self, state, column.main_button, open_menu)
	talent_layer.chose.connect(_choose_talent)
	talent_layer.discarded.connect(func(i: int): act("discard_talent", [i], talent_layer.slots[i].get("close")))
	_layer_timer = VersusTimer.new()
	_layer_timer.name = "Timer"
	_layer_timer.font_size = column.timer.font_size
	talent_layer.add_child(_layer_timer)
	var place := func() -> void:
		_layer_timer.global_position = column.timer.global_position
		_layer_timer.size = column.timer.size
	place.call()
	talent_layer.resized.connect(place, CONNECT_DEFERRED)


## 选第 i 个位置的天赋：结果到了（要等房主：天赋池的牌只有房主有），那张飞到左下角牌子上这一次的座，播完再按发生了什么重新摆
func _choose_talent(i: int) -> void:
	var stage := int(state.talent_offer().get("stage", 0))
	act("choose_talent", [i], talent_layer.slots[i].card, func(out: RunState.Outcome):
		if not out.ok() or not _talent_open():
			apply(out)
			return
		_choosing = true
		_show_others()
		talent_layer.play_chosen(i, plaque.seat_rect(stage), func():
			_choosing = false
			apply(out)))


# ---------- 观战、离开 ----------

## 开战了、离开这一页：盖着的几层收掉，拖着的牌放开
func close_layers() -> void:
	board.let_go()
	for layer in find_children("*", "Modal", true, false):
		layer.queue_free()
	_choosing = false


## 暂停着：中间一块牌子，不挡点击（齿轮还能开）
func _build_paused() -> void:
	NetHint.style_pill(_paused, UiLabel.make("ui.versus.paused", UiStyle.SERIF_HEAVY, 40, Color("fff3d0")), VersusLook.icon_rect("pre_battle", 44, UiStyle.GOLD))
	_paused.name = "Paused"
	_paused.visible = false
	add_child(_paused)


## 拍卖的回合：这一期没有拍卖的页面，压暗备战页写"拍卖中"和倒计时，到点随机分到一张，回到备战页时在手牌里
class AuctionWait extends Control:
	var timer := VersusTimer.new()

	func _init() -> void:
		name = "AuctionWait"
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_STOP
		z_index = 40
		add_child(VersusLook.dim(0.82))
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		center.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(center)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 26)
		column.mouse_filter = MOUSE_FILTER_IGNORE
		center.add_child(column)
		var title := UiLabel.title("ui.versus.auction_wait", 64, 84.0)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title)
		timer.custom_minimum_size = Vector2(320, 90)
		timer.font_size = 48
		column.add_child(timer)
