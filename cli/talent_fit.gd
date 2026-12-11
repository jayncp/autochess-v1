extends SceneTree
## 天赋的说明按卡面能放的字数过一遍（天赋卡见 docs/design/art-direction.md 3.9）：每条天赋做一张天赋卡（TalentCard），
## 按选天赋的弹窗里 PC（1920×1080）和手机（2376×1080，按样稿模拟的安全区）上的大小（TalentLayer.card_size），
## 看原来的字号折成几行、放不放得下。列出放不下的（游戏里会缩小字号）和正好占满的。只列，不改文字。
## 天赋卡上已经给以后的名字留了一行，加上名字说明能放的行数不变。
## 用法：just talent-fit

## 选天赋的弹窗量的屏幕：画布大小、安全区、是不是手机
const SCREENS := {
	"PC": [Vector2(1920, 1080), {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}, false],
	"手机": [Vector2(2376, 1080), SafeArea.MOCKUP, true],
}


func _initialize() -> void:
	TranslationServer.set_locale("zh_CN")
	var cards := {}
	for id in TalentDB.all():
		var card := TalentCard.make(id)
		root.add_child(card)
		cards[id] = card
	await process_frame
	for where in SCREENS:
		var screen: Array = SCREENS[where]
		var size := TalentLayer.card_size(screen[0], screen[1], screen[2])
		var over := []
		var full := []
		var most := 0
		var longest := ""
		for id in cards:
			var card: TalentCard = cards[id]
			card.size = size
			most = card.max_lines()
			if longest == "" or card.lines() > cards[longest].lines():
				longest = id
			var line := "  %s（%d 行）：%s" % [id, card.lines(), TalentDB.desc(id)]
			if not card.fits():
				over.append(line)
			elif card.lines() == most:
				full.append(line)
		print("%s：天赋卡 %d×%d，说明最多 %d 行；最长的是 %s，%d 行" % [where, size.x, size.y, most, longest, cards[longest].lines()])
		print("放不下（游戏里缩小了字号）：%d 条" % over.size())
		for line in over:
			print(line)
		print("正好 %d 行：%d 条" % [most, full.size()])
		for line in full:
			print(line)
		print()
	quit()
