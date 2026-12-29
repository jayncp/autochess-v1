class_name VersusStatus
extends StatusPanel
## 多人这一局的概况（docs/design/ui.md 6.12）：点左下角的牌子展开，样子和冒险的一样（StatusPanel）。回合进度下面有每一回合的对手（VersusTrack），
## 再下面是天赋。说的是所看的座位；开着的时候页面收到新的状态就调 show_view，没变不重建。

const LEGEND := [["round_talent", "ui.adventure.mark_talent"], ["round_auction", "ui.versus.auction"], ["round_win", "ui.adventure.win"],
	["round_draw", "ui.adventure.draw"], ["round_loss", "ui.adventure.loss"]]

## 现在画的数（info_of）
var info := {}


static func open(parent: Control, view: Dictionary, state: RunState, anchor_: Rect2) -> VersusStatus:
	var status := VersusStatus.new()
	status.close_on_outside = true
	status.anchor = anchor_
	status._take(info_of(view, state))
	status._build()
	parent.add_child(status)
	return status


func show_view(view: Dictionary, state: RunState, anchor_: Rect2) -> void:
	var now := info_of(view, state)
	if now == info and anchor_ == anchor:
		return
	anchor = anchor_
	_take(now)
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	_fill()
	_layout()
	_layout.call_deferred()  # 说明折行之后高度才定


## 所看的座位的天赋：有天赋的回合、每一次选的（没选的是 ""）、额外的 [{id, source}]、拿到的全部（牌子也用）
static func talents_of(state: RunState) -> Dictionary:
	var rounds: Array = state.config.versus.talent_turns
	var seats := rounds.map(func(_t): return "")
	var extras := []
	for entry in state.talents:
		var stage := int(entry.stage)
		if RunState.picked_talent(entry) and stage >= 1 and stage <= seats.size():
			seats[stage - 1] = entry.id
		else:
			extras.append({"id": entry.id, "source": entry.source})
	return {"rounds": rounds, "seats": seats, "turn": state.turn, "extras": extras,
		"taken": state.talents.map(func(t): return {"id": t.id, "turn": t.turn})}


static func info_of(view: Dictionary, state: RunState) -> Dictionary:
	return {"turn": view.turn, "seat": view.seat, "results": view.results, "avatars": view.seats.map(func(s): return s.avatar),
		"auctions": state.config.versus.auctions.map(func(a): return a.turn), "talents": talents_of(state)}


func _take(now: Dictionary) -> void:
	info = now.duplicate(true)
	talents = info.talents


## 回合进度换了行、又有额外的天赋时可能高过屏幕顶（手机）：往下挪，盖住一点牌子，叉一直点得到
func _layout() -> void:
	super()
	var over: float = SafeArea.margins(get_viewport()).top + 8 - _panel.position.y
	if over > 0:
		_panel.position.y += over
		_tip.position.y += over


func _legend() -> Array:
	return LEGEND


func _make_track() -> RoundTrack:
	var made := VersusTrack.new()
	made.show_turns(info.turn, info.results, info.avatars, talents.rounds, info.auctions)
	return made
