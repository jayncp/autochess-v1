class_name SkinGain
extends Modal
## 获得皮肤的提示（冒险的结算页，docs/design/ui.md 6.9；以后教学关通关也用）：外框同对话框，标题"获得皮肤"，新拿到的几张皮肤
## （SkinTile：用了这张皮肤的卡、品质的边、"卡名-皮肤名"），下面"去图鉴看看"（发 to_book）；右上角叉、点框外关掉。不自动换上。

signal to_book

## 卡的缩放、几张之间的空
const CARD_SCALE := 0.72
const GAP := 40.0

var skins: Array = []


static func open(parent: Node, ids: Array) -> SkinGain:
	var layer := SkinGain.new()
	layer.close_on_outside = true
	layer.skins = ids
	layer._build()
	parent.add_child(layer)
	return layer


func _build() -> void:
	var width := maxf(Dialog.WIDTH, skins.size() * (CardFace.WIDTH * CARD_SCALE + GAP) - GAP + 120 + 40)
	var column := Dialog.frame(self, tr("ui.skin_gain.title"), width)
	var tiles := HBoxContainer.new()
	tiles.name = "Skins"
	tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	tiles.add_theme_constant_override("separation", roundi(GAP))
	for id in skins:
		tiles.add_child(SkinTile.make(id, CARD_SCALE))
	column.add_child(tiles)
	column.add_child(Dialog.gap(30))
	var go := UiButton.make("ui.skin_gain.to_book", &"PrimaryButton", Vector2(300, 80), 32)
	go.name = "ToBook"
	go.touch_hit = true
	go.size_flags_horizontal = SIZE_SHRINK_CENTER
	go.pressed.connect(func():
		close()
		to_book.emit())
	column.add_child(go)
	Dialog.add_close_button(column.get_parent().get_parent(), close)
