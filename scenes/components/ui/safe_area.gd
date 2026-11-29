class_name SafeArea
## 手机的安全区（刘海、圆角、底部横条）：四边这么宽之内不放按钮、文字、图标，判定范围也不算；背景和色块可以铺到边
## （docs/design/art-direction.md 5.1）。
## 从系统读（DisplayServer.get_display_safe_area，换算到画布）；PC 是 0。左右取两边较宽的一边：横屏转过来刘海换了边，布局不用变。
## 截图工具和 just run-phone 按样稿的数模拟（MOCKUP：左右 132、底部 50）；截图还能把安全区外画成斜纹（overlay）。

## 样稿按 iPhone 横屏估的安全区
const MOCKUP := {"left": 132.0, "top": 0.0, "right": 132.0, "bottom": 50.0}

## 非空时代替系统的值，键是 left、top、right、bottom（截图、just run-phone）
static var simulated: Dictionary = MOCKUP if global_var.phone_preview else {}


## 安全区四边的宽（画布坐标）
static func margins(viewport: Viewport) -> Dictionary:
	if not simulated.is_empty():
		return simulated
	var none := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if not OS.has_feature("mobile") or viewport == null:
		return none
	var window := Vector2(DisplayServer.window_get_size())
	if window.x <= 0 or window.y <= 0:
		return none
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var k := viewport.get_visible_rect().size / window
	var side := maxf(safe.position.x, window.x - safe.end.x) * k.x
	return {"left": side, "top": safe.position.y * k.y, "right": side, "bottom": maxf(0, window.y - safe.end.y) * k.y}


## 安全区里面的范围（画布坐标）
static func rect(viewport: Viewport) -> Rect2:
	var m := margins(viewport)
	var full := viewport.get_visible_rect()
	return Rect2(full.position + Vector2(m.left, m.top), full.size - Vector2(m.left + m.right, m.top + m.bottom))


## 截图用：安全区外铺一层斜纹红色，写上宽度（像样稿的 safe=1；字体是子集化的，只写数字）
static func overlay(page: Control) -> Control:
	var image := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			image.set_pixel(x, y, Color(0.9, 0.2, 0.2, 0.5 if (x + y) % 24 < 12 else 0.22))
	var stripes := ImageTexture.create_from_image(image)
	var font: Font = preload("res://assets/fonts/sans_bold.tres")
	var layer := Control.new()
	layer.name = "SafeOverlay"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	layer.z_as_relative = false
	layer.z_index = 3000
	layer.draw.connect(func():
		var m := margins(page.get_viewport())
		var size := layer.size
		for band in [[Rect2(0, 0, m.left, size.y), m.left], [Rect2(size.x - m.right, 0, m.right, size.y), m.right],
				[Rect2(m.left, size.y - m.bottom, size.x - m.left - m.right, m.bottom), m.bottom]]:
			var area: Rect2 = band[0]
			if area.size.x > 0 and area.size.y > 0:
				layer.draw_texture_rect(stripes, area, true)
				layer.draw_string(font, area.get_center() + Vector2(-60, 9), str(roundi(band[1])), HORIZONTAL_ALIGNMENT_CENTER, 120, 26, Color.WHITE))
	page.add_child(layer)
	return layer
