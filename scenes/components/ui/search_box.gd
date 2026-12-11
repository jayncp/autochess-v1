class_name SearchBox
extends LineEdit
## 搜索框（科研模式的选卡区、调试控制台的选的面板）：主题的 SearchEdit，左边一个放大镜，右边清空的叉；手机上点击范围扩到 110

## hint 是没写字时的提示（翻译 key），width 是最窄多宽
static func make(hint: String, width: float) -> SearchBox:
	var box := SearchBox.new()
	box.theme_type_variation = &"SearchEdit"
	box.placeholder_text = hint
	box.custom_minimum_size = Vector2(width, 48)
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	box.clear_button_enabled = true
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/ui/icons/search.png")
	icon.modulate = Color(UiStyle.GOLD, 0.7)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.position = Vector2(18, 11)
	icon.size = Vector2(26, 26)
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(icon)
	return box


func _has_point(point: Vector2) -> bool:
	return HitButton.hit_rect(self, true).has_point(point)
