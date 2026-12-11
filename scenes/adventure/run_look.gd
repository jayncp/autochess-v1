class_name RunLook
## 冒险模式的一局在各处的样子（左下角的牌子、概况、结算页、单人模式的选择框、对局记录）：回合和生命的图标、一颗颗心、"6/20"。

## 一颗颗心（生命的上限一开始有几颗就几颗）：满的 life_full、空的 life_empty、上限被扣掉的 life_sealed（排在最后）
static func hearts_of(run_: AdventureRun) -> Array:
	return hearts(run_.player.life, run_.player.max_life, run_.life_cap())


## 同上，按生命、现在的上限、一开始的上限（AdventureRun.summary 的 life、max_life、life_cap）
static func hearts(life: int, max_life: int, cap: int) -> Array:
	var list := []
	for i in cap:
		list.append("life_full" if i < life else ("life_empty" if i < max_life else "life_sealed"))
	return list


## "6/20"：这一回合是大字，"/一共几回合"字号减半、贴底（结算页、单人模式的选择框）
static func round_value(turn: int, rounds: int, font_size: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(UiLabel.make(str(turn), UiStyle.SANS_BOLD, font_size, Color.WHITE))
	var total := UiLabel.make("/%d" % rounds, UiStyle.SANS_BOLD, roundi(font_size / 2.0), Color(1, 1, 1, 0.55))
	total.size_flags_vertical = Control.SIZE_SHRINK_END
	box.add_child(total)
	return box


## 冒险模式的图标（assets/ui/adventure/：回合的标记、生命的心……）
static func icon_of(name: String) -> Texture2D:
	return CardFace.cached_texture("res://assets/ui/adventure/%s.png" % name)
