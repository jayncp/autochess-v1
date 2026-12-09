extends SceneTree
## 天赋的说明按卡面能放的字数过一遍（docs/plans/adventure-ui-dev.md 第 5 节第 10 步）：每条天赋做一张天赋卡（TalentCard），
## 按选天赋时 PC（1920×1080）和手机（2376×1080）上的大小，看原来的字号折成几行、放不放得下。
## 列出放不下的（游戏里会缩小字号），和正好占满的（天赋卡以后加上名字，说明就少一行，这些会放不下）。只列，不改文字。
## 用法：just talent-fit

## 选天赋时天赋卡的大小（PendingPanel 的排法，在备战页面上量的）
const SIZES := {"PC": Vector2(387, 270.7), "手机": Vector2(382.2, 263.6)}


func _initialize() -> void:
	TranslationServer.set_locale("zh_CN")
	var cards := {}
	for id in TalentDB.all():
		var card := TalentCard.make(id)
		root.add_child(card)
		cards[id] = card
	await process_frame
	for where in SIZES:
		var over := []
		var full := []
		var most := 0
		for id in cards:
			var card: TalentCard = cards[id]
			card.size = SIZES[where]
			most = card.max_lines()
			var line := "  %s（%d 行）：%s" % [id, card.lines(), TalentDB.desc(id)]
			if not card.fits():
				over.append(line)
			elif card.lines() == most:
				full.append(line)
		print("%s：天赋卡 %d×%d，说明最多 %d 行" % [where, SIZES[where].x, SIZES[where].y, most])
		print("放不下（游戏里缩小了字号）：%d 条" % over.size())
		for line in over:
			print(line)
		print("正好 %d 行（以后加上名字就放不下）：%d 条" % [most, full.size()])
		for line in full:
			print(line)
		print()
	quit()
