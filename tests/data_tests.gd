extends RefCounted
## 数据检查：卡牌、种族、时机、词条、关卡都有中文名，词条都有说明，基础技能和词条都有飘字的饰板；列出还没有卡图的卡。
## 皮肤（data/skins.json）：每张都没问题（SkinDB.problems：卡、id、品质、解锁、图），系列、品质、解锁的条件有中文。
## 字段和 id 的合法性由 CardDB、LevelDB 加载时校验，出错会被入口（run_tests.gd）的 ErrorCatcher 捕获。
## 临时切到英文环境，确认系统语言不是中文时也能回退到中文。
## 更新公告（data/update_notes.json，UpdateNotes.problems：字段、版本号不重复、新到旧、分组的类型在翻译表里、现在的版本有一项）。
## 还有卡名（阵容码按卡名认卡）、觉醒牌（data/awakened.json）、字体覆盖（翻译表和更新公告的正文）。由 run_tests.gd 调用。

var failures: Array[String] = []


func run() -> Array[String]:
	var keys := []
	var no_art := []
	for id in CardDB.all():
		keys.append("card." + id)
		if not ResourceLoader.exists("res://assets/cards/%s.png" % id):
			no_art.append(id)
	for race in CardDB.RACES:
		keys.append("race." + race)
	for timing in CardDB.TIMINGS:
		keys.append("timing." + timing)
		keys.append("timing_desc." + timing)
	for skill in CardDB.BASE_SKILLS + CardDB.SPECIAL_SKILLS:
		if skill in CardDB.DESCRIPTIVE_SPECIALS:
			keys.append("effect." + skill)
		else:
			keys.append("keyword." + skill)
			keys.append("keyword_desc." + skill)
			# 飘字的饰板（just art 生成）：基础技能是端饰和中段，词条是圆章、中段和尖头；财富沿用钱币形的端饰
			var parts := ["cap_", "mid_"] if skill in CardDB.BASE_SKILLS or skill == "wealth" else ["medal_", "kmid_", "ktip_"]
			for part in parts:
				if not ResourceLoader.exists("res://assets/ui/fx/%s%s.png" % [part, skill]):
					failures.append("[data] 缺少飘字贴图：%s%s.png" % [part, skill])
	for scope in CardDB.SCOPES:
		keys.append("scope." + scope)
	for target in CardDB.TARGETS:
		keys.append("target." + target)
	for n in range(1, CardDB.MAX_COUNT + 1):
		keys.append("count.%d" % n)
	keys.append("keyword." + CardDB.ANY)
	keys.append("keyword.any_value")
	# 按次数算的效果的次数（数据里只有 1、2）
	for skill in CardDB.COUNTED_SPECIALS:
		keys.append_array(["times.%s.1" % skill, "times.%s.2" % skill])
	# 关卡：名字，有开场文字的（教学关）还有开场的文字；组的名字（标签页）
	for level_id in LevelDB.all():
		keys.append("level." + level_id)
		if LevelDB.has_intro(level_id):
			keys.append("level_intro." + level_id)
	for group in LevelDB.GROUPS:
		keys.append("ui.level_select." + group)
	# 衍生卡（data/derived.json）：有名字，不在 all() 里（图鉴不列）
	for derived_id in CardDB.all_derived():
		keys.append("card." + derived_id)
		if CardDB.all().has(derived_id) or not CardDB.is_derived(derived_id):
			failures.append("[data] 衍生卡 %s 不该在 all() 里" % derived_id)
	for item_id in ItemDB.all():
		keys.append_array(["item." + item_id, "item_desc." + item_id])
		# 效果牌的卡图：卡包在 assets/items/（仓库外画的），别的在 assets/ui/items/（just art 生成）
		if CardArt.item_art(item_id) == null:
			failures.append("[data] 效果牌 %s 没有卡图" % item_id)
		# 对着一张牌用的只认一种类型（拖的时候框画在哪、对谁用才不会两可）；两种都认的只给事件（只能点选）
		var def := ItemDB.item(item_id)
		if def.kind == "target" and not (def.target.get("type") is String and def.target.type in CardDB.TYPES):
			failures.append("[data] 效果牌 %s 的 target.type 只能是一种（%s），实际 %s" % [item_id, " / ".join(CardDB.TYPES), def.target.get("type")])
	# 特殊事件：名字、说明，每个选项的名字
	for event_id in EventDB.all():
		keys.append_array(["event." + event_id, "event_desc." + event_id])
		for option in EventDB.event(event_id).get("options", []):
			keys.append("event_option.%s.%s" % [event_id, option.id])
	for bot in RunConfig.load_versus().bots:
		keys.append("bot." + bot.id)
	for skin_id in SkinDB.all():
		var skin := SkinDB.skin(skin_id)
		for bad in SkinDB.problems(skin):
			failures.append("[data] 皮肤 %s：%s" % [skin_id, bad])
		keys.append("skin." + skin.series)
		for kind in ["clear", "levels"]:
			if skin.unlock.has(kind):
				keys.append("skin_unlock." + kind + ("." + skin.unlock.levels if kind == "levels" else ""))
	for quality in SkinDB.QUALITIES:
		keys.append("skin_quality." + quality)
	for talent_id in TalentDB.all():
		keys.append("talent_desc." + talent_id)
	for category in TalentDB.CATEGORIES:
		keys.append("talent_category." + category)
	# 天赋的图标（每个类别、每种品质）和天赋卡的正面、背面（just art 生成）
	for quality in [1, 2, 3]:
		var art := TalentDB.CATEGORIES.map(func(category): return "%s_%d" % [category, quality]) + ["card_%d" % quality, "back_%d" % quality]
		for name in art:
			if not ResourceLoader.exists("res://assets/ui/talents/%s.png" % name):
				failures.append("[data] 天赋的素材 assets/ui/talents/%s.png 没有" % name)
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	for key in keys:
		if tr(key) == key:
			failures.append("[data] 缺少中文名：%s" % key)
	TranslationServer.set_locale(locale)
	for bad in UpdateNotes.problems():
		failures.append("[data] 更新公告：%s" % bad)
	_check_card_names()
	_check_awakened()
	_check_font_coverage()
	print("数据检查：%d 张卡（另有 %d 张觉醒牌），%d 种效果牌，%d 条天赋，%d 个关卡，%d 张皮肤，%d 版更新公告" % [CardDB.all().size(),
		CardDB.all_awakened().size(), ItemDB.all().size(), TalentDB.all().size(), LevelDB.all().size(), SkinDB.all().size(),
		UpdateNotes.entries().size()])
	if not no_art.is_empty():
		print("  还没有卡图的卡：%s" % ", ".join(no_art))
	return failures


## 阵容码按卡名认卡：卡名互不重复、不和别的卡的 id 相同，卡名里没有分隔符（+ / 和全角的 ＋ ／）
func _check_card_names() -> void:
	var names := {}
	for id in CardDB.all().keys() + CardDB.all_derived().keys():
		var name := tr("card." + id)
		for mark in ["+", "/", "＋", "／", "*", "＊"]:
			if mark in name:
				failures.append("[data] 卡名里不能有 %s：%s（%s）" % [mark, name, id])
		if names.has(name) or name != id and CardDB.all().has(name):
			failures.append("[data] 卡名重复：%s（%s、%s）" % [name, id, names.get(name, name)])
		names[name] = id


## 觉醒牌（data/awakened.json，由 just awaken 生成）：每张都有原卡，三个函数换算得回来；
## 序号、类型、星级、种族、时机和原卡相同（觉醒只改数值）
func _check_awakened() -> void:
	for id in CardDB.all_awakened():
		var base := CardDB.base_id(id)
		if base == id or not CardDB.all().has(base):
			failures.append("[data] 觉醒牌 %s 没有原卡" % id)
			continue
		if not CardDB.is_awakened(id) or CardDB.is_awakened(base) or CardDB.awakened_id(base) != id or CardDB.awakened_id(id) != id:
			failures.append("[data] 觉醒牌 %s 的换算不对" % id)
		var awakened := CardDB.card(id)
		var original := CardDB.card(base)
		for field in ["no", "type", "star", "races", "timing_1", "timing_2"]:
			if awakened.get(field) != original.get(field):
				failures.append("[data] 觉醒牌 %s 的 %s 和原卡不同" % [id, field])
		if CardDB.card_name(id) != tr("card." + base) + CardDB.AWAKENED_MARK:
			failures.append("[data] 觉醒牌 %s 的卡名应是原卡名加 %s：%s" % [id, CardDB.AWAKENED_MARK, CardDB.card_name(id)])
	for id in CardDB.ids("equipment"):
		if CardDB.awakened_id(id) != "":
			failures.append("[data] 装备 %s 不应有觉醒版" % id)
	if CardDB.all().keys().any(CardDB.is_awakened):
		failures.append("[data] CardDB.all() 不应含觉醒牌")


## 字体是子集化的（just fonts）：翻译表和更新公告里的每个字都要在两种字体里，缺了就重新子集化
func _check_font_coverage() -> void:
	var fonts := ["res://assets/fonts/NotoSansSC.ttf", "res://assets/fonts/NotoSerifSC-Bold.ttf"].map(func(path): return load(path))
	var missing := {}
	# 觉醒牌的卡名是代码拼的，加的记号不在翻译表里
	if fonts.any(func(font): return not font.has_char(CardDB.AWAKENED_MARK.unicode_at(0))):
		missing[CardDB.AWAKENED_MARK] = true
	# 翻译表，和直接写在数据文件里的更新公告的正文（just fonts 也把它算进字符集）
	var files := Array(DirAccess.get_files_at("res://i18n")).filter(func(f): return f.ends_with(".csv")).map(func(f): return "res://i18n/" + f)
	for path in files + [UpdateNotes.PATH]:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			for i in line.length():
				var code := line.unicode_at(i)
				if code >= 0x20 and fonts.any(func(font): return not font.has_char(code)):
					missing[line[i]] = true
	if not missing.is_empty():
		failures.append("[data] 字体缺字（运行 just fonts 重新子集化）：%s" % "".join(missing.keys()))
