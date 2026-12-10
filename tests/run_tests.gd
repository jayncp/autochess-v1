extends SceneTree
## 测试入口：战斗用例（含镜像检查）+ 存档 + 冒烟流程。
## 设置和存档用测试专用的文件（test_*），不读写玩家的存档。
## 运行中出现任何错误都算失败；协程因错误中断而卡住时，由看门狗判失败。
## 用法：just test

const Harness := preload("res://tests/battle_harness.gd")
const RunStateTests := preload("res://tests/run_state_tests.gd")
const AdventureTests := preload("res://tests/adventure_tests.gd")
const RunRecordTests := preload("res://tests/run_record_tests.gd")
const TalentTests := preload("res://tests/talent_tests.gd")
const CardTagsTests := preload("res://tests/card_tags_tests.gd")
const TargetItemsTests := preload("res://tests/target_items_tests.gd")
const EventTests := preload("res://tests/event_tests.gd")
const DebugToolsTests := preload("res://tests/debug_tools_tests.gd")
const ShopPageTests := preload("res://tests/shop_page_tests.gd")
const AdventurePageTests := preload("res://tests/adventure_page_tests.gd")
const RecordsPageTests := preload("res://tests/records_page_tests.gd")
const DebugPageTests := preload("res://tests/debug_page_tests.gd")
## 回放开头的停顿（battle_manager.PACE.start），不属于任何时点
const PACE_START := 0.4
const TIMEOUT_SEC := 300.0
## 能打赢的摆法（冒烟用例里关卡的解），冒烟流程用它记通关。猪突猛进在数值校正后没有解（待重做），用虎虎生风
const WINNING := {"tiger_gale": [["tiger_man", "lionheart"], ["half_elf", "venom_fang"], ["shield_guard", ""], ["tiger_man", ""]]}
## 卡牌数据的校验用例：合法和不合法的写法各一张卡
const CARD_CHECKS_PATH := "res://tests/cases/card_checks.json"
## 阵容码的用例（正式卡）：docs/plans/lineup-code.md 第 3 节
const LINEUP_CODES_PATH := "res://tests/cases/lineup_codes.json"
const TestFiles := preload("res://tests/test_files.gd")


class ErrorCatcher extends Logger:
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			errors.append("%s:%d %s %s" % [file, line, code, rationale])


var _catcher := ErrorCatcher.new()
var _failures: Array[String] = []


func _initialize() -> void:
	OS.add_logger(_catcher)
	create_timer(TIMEOUT_SEC).timeout.connect(_on_timeout)
	# 设置、进度、对局记录都用这个进程自己的临时目录（user://test_<进程号>/），跑完删掉
	GameSettings.path = TestFiles.path("settings.cfg")
	SaveData.path = TestFiles.path("save.json")
	RunRecord.dir = TestFiles.path("records/adventure")
	_remove_test_files()
	await process_frame
	_check_data()
	_run_lineup_codes()
	_failures.append_array(RunStateTests.new().run())
	_failures.append_array(AdventureTests.new().run())
	_failures.append_array(RunRecordTests.new().run())
	_failures.append_array(TalentTests.new().run())
	_failures.append_array(CardTagsTests.new().run())
	_failures.append_array(TargetItemsTests.new().run())
	_failures.append_array(EventTests.new().run())
	_failures.append_array(DebugToolsTests.new().run())
	# 测试卡（tests/cases/cards.json）只在规则用例、单元测试、回放检查里用，之后移除，不影响数据检查和冒烟流程
	Harness.add_test_cards()
	_run_battle_cases()
	_run_unit_tests()
	_run_save_tests()
	await _run_replay_checks()
	Harness.remove_test_cards()
	await _run_smoke()
	await _frames(3)  # 让 queue_free 的节点真正释放，避免退出时报泄漏
	TestFiles.remove()
	_finish()


## 数据检查：卡牌、种族、时机、词条、关卡都有中文名，词条都有说明，基础技能和词条都有飘字的饰板；列出还没有卡图的卡。
## 字段和 id 的合法性由 CardDB、LevelDB 加载时校验，出错会被 ErrorCatcher 捕获。
## 临时切到英文环境，确认系统语言不是中文时也能回退到中文。
func _check_data() -> void:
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
					_failures.append("[data] 缺少飘字贴图：%s%s.png" % [part, skill])
	for scope in CardDB.SCOPES:
		keys.append("scope." + scope)
	for target in CardDB.TARGETS:
		keys.append("target." + target)
	keys.append("keyword." + CardDB.ANY)
	keys.append("keyword.any_value")
	# 按次数算的效果的次数（数据里只有 1、2）
	for skill in CardDB.COUNTED_SPECIALS:
		keys.append_array(["times.%s.1" % skill, "times.%s.2" % skill])
	for level_id in LevelDB.all():
		keys.append("level." + level_id)
	# 衍生卡（data/derived.json）：有名字，不在 all() 里（图鉴不列）
	for derived_id in CardDB.all_derived():
		keys.append("card." + derived_id)
		if CardDB.all().has(derived_id) or not CardDB.is_derived(derived_id):
			_failures.append("[data] 衍生卡 %s 不该在 all() 里" % derived_id)
	for item_id in ItemDB.all():
		keys.append_array(["item." + item_id, "item_desc." + item_id])
		# 效果牌的卡图：卡包在 assets/items/（仓库外画的），别的在 assets/ui/items/（just art 生成）
		if CardFace.item_art(item_id) == null:
			_failures.append("[data] 效果牌 %s 没有卡图" % item_id)
	# 特殊事件：名字、说明，每个选项的名字
	for event_id in EventDB.all():
		keys.append_array(["event." + event_id, "event_desc." + event_id])
		for option in EventDB.event(event_id).get("options", []):
			keys.append("event_option.%s.%s" % [event_id, option.id])
	for talent_id in TalentDB.all():
		keys.append("talent_desc." + talent_id)
	for category in TalentDB.CATEGORIES:
		keys.append("talent_category." + category)
	# 天赋的图标（每个类别、每种品质）和天赋卡的正面、背面（just art 生成）
	for quality in [1, 2, 3]:
		var art := TalentDB.CATEGORIES.map(func(category): return "%s_%d" % [category, quality]) + ["card_%d" % quality, "back_%d" % quality]
		for name in art:
			if not ResourceLoader.exists("res://assets/ui/talents/%s.png" % name):
				_failures.append("[data] 天赋的素材 assets/ui/talents/%s.png 没有" % name)
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	for key in keys:
		if tr(key) == key:
			_failures.append("[data] 缺少中文名：%s" % key)
	TranslationServer.set_locale(locale)
	_check_card_names()
	_check_awakened()
	_check_font_coverage()
	print("数据检查：%d 张卡（另有 %d 张觉醒牌），%d 种效果牌，%d 条天赋，%d 个关卡" % [CardDB.all().size(), CardDB.all_awakened().size(),
		ItemDB.all().size(), TalentDB.all().size(), LevelDB.all().size()])
	if not no_art.is_empty():
		print("  还没有卡图的卡：%s" % ", ".join(no_art))


## 阵容码按卡名认卡：卡名互不重复、不和别的卡的 id 相同，卡名里没有分隔符（+ / 和全角的 ＋ ／）
func _check_card_names() -> void:
	var names := {}
	for id in CardDB.all().keys() + CardDB.all_derived().keys():
		var name := tr("card." + id)
		for mark in ["+", "/", "＋", "／", "*", "＊"]:
			if mark in name:
				_failures.append("[data] 卡名里不能有 %s：%s（%s）" % [mark, name, id])
		if names.has(name) or name != id and CardDB.all().has(name):
			_failures.append("[data] 卡名重复：%s（%s、%s）" % [name, id, names.get(name, name)])
		names[name] = id


## 觉醒牌（data/awakened.json，由 just awaken 生成）：每张都有原卡，三个函数换算得回来；
## 序号、类型、星级、种族、时机和原卡相同（觉醒只改数值）
func _check_awakened() -> void:
	for id in CardDB.all_awakened():
		var base := CardDB.base_id(id)
		if base == id or not CardDB.all().has(base):
			_failures.append("[data] 觉醒牌 %s 没有原卡" % id)
			continue
		if not CardDB.is_awakened(id) or CardDB.is_awakened(base) or CardDB.awakened_id(base) != id or CardDB.awakened_id(id) != id:
			_failures.append("[data] 觉醒牌 %s 的换算不对" % id)
		var awakened := CardDB.card(id)
		var original := CardDB.card(base)
		for field in ["no", "type", "star", "races", "timing_1", "timing_2"]:
			if awakened.get(field) != original.get(field):
				_failures.append("[data] 觉醒牌 %s 的 %s 和原卡不同" % [id, field])
		if CardDB.card_name(id) != tr("card." + base) + CardDB.AWAKENED_MARK:
			_failures.append("[data] 觉醒牌 %s 的卡名应是原卡名加 %s：%s" % [id, CardDB.AWAKENED_MARK, CardDB.card_name(id)])
	for id in CardDB.ids("equipment"):
		if CardDB.awakened_id(id) != "":
			_failures.append("[data] 装备 %s 不应有觉醒版" % id)
	if CardDB.all().keys().any(CardDB.is_awakened):
		_failures.append("[data] CardDB.all() 不应含觉醒牌")


## 字体是子集化的（just fonts）：翻译表里的每个字都要在两种字体里，缺了就重新子集化
func _check_font_coverage() -> void:
	var fonts := ["res://assets/fonts/NotoSansSC.ttf", "res://assets/fonts/NotoSerifSC-Bold.ttf"].map(func(path): return load(path))
	var missing := {}
	# 觉醒牌的卡名是代码拼的，加的记号不在翻译表里
	if fonts.any(func(font): return not font.has_char(CardDB.AWAKENED_MARK.unicode_at(0))):
		missing[CardDB.AWAKENED_MARK] = true
	for table in DirAccess.get_files_at("res://i18n"):
		if not table.ends_with(".csv"):
			continue
		for line in FileAccess.get_file_as_string("res://i18n/" + table).split("\n"):
			for i in line.length():
				var code := line.unicode_at(i)
				if code >= 0x20 and fonts.any(func(font): return not font.has_char(code)):
					missing[line[i]] = true
	if not missing.is_empty():
		_failures.append("[data] 字体缺字（运行 just fonts 重新子集化）：%s" % "".join(missing.keys()))


## 阵容码（tests/cases/lineup_codes.json，正式卡）：写出的文字、读回的卡位和问题都符合期望，写出的再读回来不变；
## 有 setup 的是"加人、改人之后"，先改卡牌数据或翻译，核对完撤销。最后全部卡各写一次再读回来
func _run_lineup_codes() -> void:
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(LINEUP_CODES_PATH))
	var numbers := {}
	for c in cases:
		numbers[int(c.case)] = true
		var label := "[lineup-code %d] %s" % [c.case, c.note]
		var undo := _lineup_setup(c.get("setup", {}))
		if c.has("lineup") and LineupCode.write(c.lineup) != c.text:
			_failures.append("%s：应写成 %s，实际 %s" % [label, c.text, LineupCode.write(c.lineup)])
		var result := LineupCode.read(c.text)
		var slots: Array = c.get("slots", c.get("lineup", []))
		slots = slots.duplicate()
		while slots.size() < LineupCode.SLOTS:
			slots.append([])
		if result.slots != slots:
			_failures.append("%s：应读成 %s，实际 %s" % [label, slots, result.slots])
		var problems: Array = _json_ints(c.get("problems", []))
		if result.problems != problems:
			_failures.append("%s：问题应是 %s，实际 %s" % [label, problems, result.problems])
		if c.has("lineup") and LineupCode.write(result.slots) != c.text:
			_failures.append("%s：读回来再写应不变，实际 %s" % [label, LineupCode.write(result.slots)])
		undo.call()
	var characters := CardDB.ids("character")
	for id in CardDB.all().keys() + CardDB.all_awakened().keys():
		var lineup := [[id, ""]] if id in characters or CardDB.is_awakened(id) else [[characters[0], id]]
		var result := LineupCode.read(LineupCode.write(lineup))
		if result.slots.slice(0, 1) != lineup or not result.problems.is_empty():
			_failures.append("[lineup-code] %s 写成 %s，读回来是 %s %s" % [id, LineupCode.write(lineup), result.slots[0], result.problems])
	print("阵容码：%d 条用例（%d 项），全部 %d 张卡（含觉醒牌）写一次再读回来" % [numbers.size(), cases.size(), CardDB.all().size() + CardDB.all_awakened().size()])


## 阵容码用例的前提：add 加卡（names 是它们的名字），change 改卡的字段，remove 删卡，rename_id 改 id（名字不变），
## locale 换语言（names 是这种语言的卡名）。返回撤销的函数
func _lineup_setup(setup: Dictionary) -> Callable:
	var cards := CardDB.all()
	var saved := cards.duplicate()
	var locale := TranslationServer.get_locale()
	var names := Translation.new()
	names.locale = setup.get("locale", "zh_CN")
	for id in setup.get("names", {}):
		names.add_message("card." + id, setup.names[id])
	CardDB.add_cards(setup.get("add", []))
	for id in setup.get("change", {}):
		cards[id] = cards[id].duplicate(true)
		cards[id].merge(setup.change[id], true)
	for id in setup.get("remove", []):
		cards.erase(id)
	for id in setup.get("rename_id", {}):
		var renamed: Dictionary = cards[id].duplicate(true)
		renamed.id = setup.rename_id[id]
		names.add_message("card." + renamed.id, tr("card." + id))
		cards.erase(id)
		cards[renamed.id] = renamed
	TranslationServer.add_translation(names)
	if setup.has("locale"):
		TranslationServer.set_locale(setup.locale)
	return func() -> void:
		TranslationServer.set_locale(locale)
		TranslationServer.remove_translation(names)
		cards.clear()
		cards.merge(saved)


## JSON 读出的数都是 float，整数换回 int 再比较
func _json_ints(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(_json_ints)
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _json_ints(value[key])
		return out
	return value


## 规则用例（只用测试卡）：结果符合期望；冒烟用例（正式卡）：关卡的解要赢。都检查交换左右后对称、事件日志自洽
func _run_battle_cases() -> void:
	var test_ids := Harness.test_cards().map(func(c): return c.id)
	var cases := Harness.load_cases(Harness.CASES_PATH)
	for c in cases:
		for unit in c.p1 + c.p2:
			for id in unit:
				if id and id not in test_ids:
					_failures.append("[%s] 规则用例只用测试卡，%s 是正式卡" % [c.id, id])
		_check_case(c, Harness.run(c.p1, c.p2), c.expect)
	var smoke := Harness.load_cases(Harness.SMOKE_PATH)
	for c in smoke:
		var result := Harness.run(c.p1, c.p2)
		_check_case(c, result, null)
		if c.has("expect") and result.winner != int(c.expect.winner):
			_failures.append("[%s] 应该是 P%d 胜，实际 %s" % [c.id, c.expect.winner, Harness.outcome(result)])
	print("战斗用例：规则 %d 条，冒烟 %d 条" % [cases.size(), smoke.size()])


func _check_case(c: Dictionary, result: Dictionary, expect) -> void:
	if expect != null and not Harness.same(result, expect):
		_failures.append("[%s] 期望 %s，实际 %s" % [c.id, expect, Harness.outcome(result)])
	var inconsistency := Harness.check_events(result)
	if inconsistency != "":
		_failures.append("[%s] 事件日志不自洽：%s" % [c.id, inconsistency])
	var mirrored := Harness.run(c.p2, c.p1)
	if not Harness.same(mirrored, Harness.mirror(result)):
		_failures.append("[%s] 交换左右后结果不对称：%s" % [c.id, Harness.outcome(mirrored)])


## 只测对战用例触发不到的情况；都用测试卡
func _run_unit_tests() -> void:
	# 相邻两个单位同时阵亡时都要移除（B6；现有卡牌只有交战位会阵亡，对战中触发不到，湮灭会触发）
	var sim := BattleSim.new([["t_soldier", ""], ["t_soldier", ""], ["t_soldier", ""]], [["t_pixie", ""]])
	sim.fields[1][0].strength = 0
	sim.fields[1][1].strength = -1
	sim.settle_death()
	if sim.fields[1].map(func(u): return u.uid) != ["1-2"]:
		_failures.append("[unit-death-adjacent] 相邻两个阵亡单位应一起移除，实际剩余 %s" % [sim.fields[1].map(func(u): return u.uid)])
	_test_annihilate()
	_test_overlay()
	_test_bonus_sources()
	_test_event_details()
	_test_skill_text()
	_test_awakened_text()
	_test_awakening_changes()
	_test_live_specials()
	_test_card_checks()
	_test_badge_placed()
	print("单元测试：9 组")


## 卡牌数据的校验（tests/cases/card_checks.json，和 Rust 版共用）：ok 的要通过，其余每张都要报出问题
func _test_card_checks() -> void:
	for entry in Harness.load_cases(CARD_CHECKS_PATH):
		var bad := CardDB.problems(CardDB._normalize(entry.card))
		if bad.is_empty() != entry.ok:
			_failures.append("[unit-card-checks] %s：%s" % [entry.note, "应该通过，实际报 %s" % [bad] if entry.ok else "应该报错，实际通过"])


## 湮灭（目前没有卡带湮灭）：打对方全体、走伤害流程；同一时间节点先腐蚀后湮灭，所以庇护挡的是腐蚀
func _test_annihilate() -> void:
	var sim := BattleSim.new([["t_soldier", ""]], [["t_paladin", ""], ["t_soldier", ""], ["t_shield_guard", ""], ["t_soldier", ""]])
	var actor = sim.fields[1][0]
	actor.base_skills = {"corrode": 2, "annihilate": 3}
	sim.resolve_timing([actor], "on_enter")
	sim.settle_death()
	var got := {
		"strengths": sim.fields[2].map(func(u): return u.strength),
		"paladin_shelter": sim.fields[2][0].special_skills.has("shelter"),
		"beats": sim.events.filter(func(e): return e.type == "beat").map(func(e): return e.skill),
	}
	# 圣骑士 8：腐蚀 2 被庇护挡下，湮灭 3 打中 → 5；士兵 3 → 0 阵亡；盾卫 6 坚固 4 → 不掉血
	var expected := {"strengths": [5, 6], "paladin_shelter": false, "beats": ["corrode", "annihilate"]}
	if got != expected:
		_failures.append("[unit-annihilate] 期望 %s，实际 %s" % [expected, got])


## 格子模型：逐格覆盖（有就覆盖，"clear" 清空，{} 和省略等价都沿用），再把两格合并
func _test_overlay() -> void:
	var vulture := CardDB.card("t_vulture")  # 秃鹫：7，交战，狂暴3、腐蚀2
	var paladin := CardDB.card("t_paladin")  # 圣骑士：入场，庇护
	var guard := CardDB.card("t_shield_guard")  # 盾卫：坚固4
	var cases := [
		[guard, CardDB.card("t_holy_shield"), "special_source", "t_holy_shield", "特殊技能来自装备"],
		[guard, CardDB.card("t_lionheart"), "special_source", "t_shield_guard", "装备没有特殊技能，来源是角色"],
		[vulture, {"skills_1": {"corrode": 15}}, "base_skills", {"corrode": 15}, "基础技能-1 覆盖"],
		[vulture, {"strength": 12, "skills_1": "clear"}, "base_skills", {}, "基础技能-1 清空（空心）"],
		[vulture, {"strength": 12, "skills_1": "clear"}, "strength", 19, "战斗力相加"],
		[vulture, {"skills_2": {"rage": 2}}, "base_skills", {"rage": 5, "corrode": 2}, "两格同名相加"],
		[vulture, {"timing_1": "clear", "timing_2": ["pre_battle"]}, "timings", ["pre_battle"], "时机-1 清空，时机-2 保留"],
		[{"strength": 1, "timing_2": ["on_enter"], "skills_2": {"rage": 1}}, {"skills_2": {"rally": 1}}, "base_skills", {"rally": 1}, "装备填 2 也是覆盖角色的 2"],
		[{"strength": 1, "timing_2": ["on_enter"]}, {"timing_1": ["pre_battle"]}, "timings", ["pre_battle", "on_enter"], "时机两格取并集"],
		[{"strength": 1, "timing_1": ["on_engage", "pre_battle"]}, {"timing_2": ["on_enter", "on_engage"]}, "timings", ["pre_battle", "on_enter", "on_engage"],
			"一格多个时机；同一个时机出现两次只算一次，按显示顺序"],
		[paladin, {"special_skills": "clear"}, "special_skills", {}, "特殊技能清空"],
		[paladin, {"special_skills": {"lethal": null}}, "special_skills", {"lethal": null}, "特殊技能整体覆盖"],
		[CardDB.card("t_clockwork_witch"), CardDB.card("t_ruyi_staff"), "base_skills", {"rage": 10, "rally": 2}, "千机魔女：从装备获得的基础技能翻倍"],
		[CardDB.card("t_clockwork_witch"), CardDB.card("t_ruyi_staff"), "strength", 35, "千机魔女：从装备获得的战斗力翻倍"],
		[CardDB.card("t_clockwork_witch"), CardDB.card("t_void_heart"), "strength", 45, "千机魔女带虚无之心：特殊技能被清空，不翻倍"],
		[CardDB.card("t_witch_3"), CardDB.card("t_ruyi_staff"), "base_skills", {"rage": 15, "rally": 2}, "千机魔女：倍数是参数，3 倍"],
		[CardDB.card("t_witch_3"), CardDB.card("t_ruyi_staff"), "strength", 45, "千机魔女：从装备获得的战斗力 3 倍"],
		[CardDB.card("t_tiger_man"), CardDB.card("t_clockwork_box"), "base_skills", {"rage": 4, "rally": 2}, "千机之匣：自身的基础技能在合并时翻倍"],
		[CardDB.card("t_tiger_man"), CardDB.card("t_clockwork_box"), "strength", 18, "千机之匣：战斗力在合并时翻倍"],
	]
	for c in cases:
		var got = CardDB.combine_data(c[0], c[1])[c[2]]
		if got != c[3]:
			_failures.append("[unit-overlay] %s：期望 %s，实际 %s" % [c[4], c[3], got])
	# 卡面印的数（不翻倍）：卡面据此把翻倍的标紫
	var printed := CardDB.combine_data(CardDB.card("t_clockwork_witch"), CardDB.card("t_ruyi_staff"), true)
	if [printed.strength, printed.base_skills] != [25, {"rage": 5, "rally": 2}]:
		_failures.append("[unit-overlay] 千机魔女带如意金箍棒印的是 25、狂暴5、集结2，实际 %s %s" % [printed.strength, printed.base_skills])


## 结算加成（蟾蜍）记在腐蚀伤害上，回放据此在持有者身上弹名字
func _test_bonus_sources() -> void:
	# 伤害记下发动者（后面那只蟾蜍在第 2 位，腐蚀是第 1 位发动的）
	var hits: Array = BattleSim.simulate([["t_toad", ""], ["t_toad", ""]], [["t_pixie", ""]]).events.filter(func(e): return e.type == "beat" and e.skill == "corrode")
	if hits.is_empty() or hits[0].effects[0].get("boosts") != ["1-0", "1-1"]:
		_failures.append("[unit-bonus] 蟾蜍的腐蚀应记下加成来源 1-0、1-1")
	elif hits[0].effects[0].by != "1-0":
		_failures.append("[unit-bonus] 腐蚀伤害的 by 应是发动者 1-0，实际 %s" % hits[0].effects[0].by)


## 事件日志里出现了哪些新机制（回放检查用来确认阵容覆盖到）
func _event_marks(events: Array) -> Array:
	var marks := {}
	for e in events:
		marks[e.type] = true
		for f in e.get("effects", []):
			if f.kind in ["grant", "copy", "clear", "raise"]:
				marks[f.kind if e.type == "special" else f.kind + "@" + e.type] = true
			if f.has("again"):
				marks["again"] = true
			if f.kind == "wealth":
				marks["wealth"] = true
			# 描述型特殊技能加的战斗力、造成的伤害，记效果的 id
			if f.kind == "buff" and f.skill in CardDB.DESCRIPTIVE_SPECIALS:
				marks[f.skill] = true
			if f.kind == "damage" and f.source in CardDB.DESCRIPTIVE_SPECIALS:
				marks[f.source + "@immune" if f.has("immune") else f.source] = true
			if f.has("halved"):
				marks["halved"] = true
		if e.type == "clash":
			for k in 2:
				var attacker: Dictionary = _unit_info(events, e.effects[1 - k].by)
				if attacker.special_skills.has("lethal") and e.attacks[k] != BattleSim.LETHAL_ATTACK:
					marks["immune"] = true
		# 觉醒牌：一个持有者带来的第二次多结算、第三轮；一下清除、获得了三位以上（前四位、下四位）
		for f in e.get("effects", []):
			if f.get("again") == 2 and e.effects.any(func(g): return g.get("again") == 1 and g.get("again_by") == f.again_by):
				marks["again-twice"] = true
		if e.type == "round" and e.round == 3:
			var second: Array = events.filter(func(g): return g.type == "round" and g.round == 2 and g.units == e.units)
			if not second.is_empty() and second[-1].sources == e.sources:
				marks["round-twice"] = true
		if e.type == "special" and e.skill in ["clear_skills", "grant"]:
			var counts := {}
			for f in e.effects:
				counts[f.source] = counts.get(f.source, 0) + 1
			if counts.values().any(func(n): return n > 2):
				marks[e.skill + "-four"] = true
	return marks.keys()


func _unit_info(events: Array, uid: String) -> Dictionary:
	for u in events[0].p1 + events[0].p2:
		if u.uid == uid:
			return u
	return {}


## 回放依赖的事件细节（结果由规则用例检查）：多一次的标记、多一轮的来源、协战按位置分开、神佑给的层数
func _test_event_details() -> void:
	var cases := Harness.load_cases(Harness.CASES_PATH)
	var events := func(id: String) -> Array:
		var c: Dictionary = cases.filter(func(x): return x.id == id)[0]
		return BattleSim.simulate(c.p1, c.p2).events
	var corrode: Array = events.call("rule-extra-resolve").filter(func(e): return e.type == "beat" and e.skill == "corrode")[0].effects
	var again := corrode.filter(func(f): return f.has("again")).map(func(f): return [f.kind, f.again, f.again_by])
	if again != [["damage", 1, "1-0"]]:
		_failures.append("[unit-events] 多一次的那一下应标 again 1、来自 1-0，实际 %s" % [again])
	var rounds: Array = events.call("rule-extra-round-stack").filter(func(e): return e.type == "round").map(func(e): return [e.round, e.units, e.sources])
	if rounds != [[2, ["1-0"], ["1-0"]], [3, ["1-0"], ["1-1"]]]:
		_failures.append("[unit-events] 熊猫大侠的两次多一轮应来自自己和金甲虎王，实际 %s" % [rounds])
	# 多两次、多两轮：和两个持有者各带来一次的写法一样，只是来源都是同一个
	var twice: Array = events.call("rule-times-resolve").filter(func(e): return e.type == "beat" and e.skill == "corrode")[0].effects
	again = twice.filter(func(f): return f.has("again")).map(func(f): return [f.again, f.again_by])
	if again != [[1, "1-0"], [2, "1-0"]]:
		_failures.append("[unit-events] 多结算两次应标 again 1、2，都来自 1-0，实际 %s" % [again])
	rounds = events.call("rule-times-round").filter(func(e): return e.type == "round").map(func(e): return [e.round, e.units, e.sources])
	if rounds != [[2, ["1-0"], ["1-0"]], [3, ["1-0"], ["1-0"]]]:
		_failures.append("[unit-events] 熊猫大侠（觉醒）的两轮应都来自自己，实际 %s" % [rounds])
	var assists: Array = events.call("rule-assist-order").filter(func(e): return e.type == "assist").map(func(e): return e.effects.map(func(f): return f.by))
	if assists != [["1-1"], ["1-2"]]:
		_failures.append("[unit-events] 协战应按位置分成两个事件（1-1、1-2），实际 %s" % [assists])
	var grants: Array = events.call("rule-extra-round-special").filter(func(e): return e.type == "special" and e.skill == "bless").map(
		func(e): return e.effects.map(func(f): return [f.unit, f.skill, f.amount, f.value]))
	if grants != [[["1-1", "shelter", 2, 2]], [["1-1", "shelter", 2, 4]]]:
		_failures.append("[unit-events] 神佑两轮应给骑士王 2、4 层庇护，实际 %s" % [grants])
	# 千机之匣：获得的基础技能数值也 ×2（圣咏者给的集结1，带千机之匣的士兵 +2）
	var gained: Array = events.call("rule-double-skills-gained").filter(func(e): return e.type == "special" and e.skill == "grant")[0].effects
	if gained.map(func(f): return [f.unit, f.amount, f.value]) != [["1-0", 1, 1], ["1-1", 2, 6]]:
		_failures.append("[unit-events] 带千机之匣的士兵应获得集结 2（4 → 6），实际 %s" % [gained])
	# 美杜莎只清前两位，第 3 位的集结值还在
	var cleared: Array = events.call("rule-clear").filter(func(e): return e.type == "special" and e.skill == "clear_skills")[0].effects
	if cleared.map(func(f): return [f.unit, f.skills]) != [["2-0", ["rally"]], ["2-1", ["rage"]]]:
		_failures.append("[unit-events] 美杜莎入场应清除 2-0 的集结、2-1 的狂暴，实际 %s" % [cleared])
	cleared = events.call("rule-clear-first-four").filter(func(e): return e.type == "special" and e.skill == "clear_skills")[0].effects
	if cleared.map(func(f): return f.unit) != ["2-0", "2-1", "2-2", "2-3"]:
		_failures.append("[unit-events] 前四位的美杜莎入场应清除 2-0 到 2-3，实际 %s" % [cleared])
	# 尤姆卡克斯：没有基础技能的不加，财富是特殊技能也不加
	var raised: Array = events.call("rule-raise-all").filter(func(e): return e.type == "special").map(
		func(e): return e.effects.map(func(f): return [f.unit, f.skill, f.value]))
	if raised != [[["1-0", "rally", 3], ["1-0", "inspire", 4]]]:
		_failures.append("[unit-events] 尤姆卡克斯应只加集结、振奋，实际 %s" % [raised])
	# 萨满：两下腐蚀都结算完才加，中间数值不变；士兵没有腐蚀，不加
	var beat: Array = events.call("rule-raise-after-trigger").filter(func(e): return e.type == "beat" and e.skill == "corrode")[0].effects
	var order := beat.map(func(f): return [f.kind, f.unit, f.get("value", f.get("amount"))])
	if order != [["damage", "2-0", 7], ["damage", "2-0", 7], ["raise", "1-0", 8], ["raise", "1-1", 7]]:
		_failures.append("[unit-events] 萨满的腐蚀加成顺序不对：%s" % [order])
	# 对方结算时己方全体加：多一次的那一下带 again，来源是带镜子的单位
	var mirror: Array = events.call("rule-enemy-resolve").filter(func(e): return e.type == "beat" and e.skill == "corrode")[0].effects
	var gains := mirror.filter(func(f): return f.kind == "buff").map(func(f): return [f.source, f.unit, f.skill, f.get("again", 0)])
	var by_mirror := "on_enemy_resolve_gain_all"
	if gains != [["1-0", "1-0", by_mirror, 0], ["1-0", "1-1", by_mirror, 0], ["1-0", "1-0", by_mirror, 1], ["1-0", "1-1", by_mirror, 1]]:
		_failures.append("[unit-events] 镜子的加成应是每一下己方全体各一条，实际 %s" % [gains])
	# 致命伤害打在免疫致命的单位上：0 点，带 immune；战前减半的伤害带 halved
	var immune: Dictionary = events.call("rule-execute-immune").filter(func(e): return e.type == "special" and e.skill == "execute")[0].effects[0]
	if [immune.amount, immune.dealt, immune.get("immune")] != [0, 0, true]:
		_failures.append("[unit-events] 致命伤害打免疫致命应是 0 点、带 immune，实际 %s" % [immune])
	var halved: Dictionary = events.call("rule-halve").filter(func(e): return e.type == "beat")[0].effects[0]
	if [halved.amount, halved.sturdy, halved.dealt, halved.get("halved")] != [10, 3, 4, true]:
		_failures.append("[unit-events] 战前减半应记 10、坚固 3、实际 4、带 halved，实际 %s" % [halved])
	# 鹦鹉：copy 记下获得之后自己的基础技能
	var copied: Dictionary = events.call("rule-copy").filter(func(e): return e.type == "special" and e.skill == "copy_skills")[0].effects[0]
	if [copied.from, copied.skills] != ["2-0", {"rage": 5, "corrode": 2}]:
		_failures.append("[unit-events] 鹦鹉应从 2-0 获得后是狂暴5、腐蚀2，实际 %s" % [copied])
	var copies: Array = events.call("rule-times-copy").filter(func(e): return e.type == "special" and e.skill == "copy_skills")[0].effects
	if copies.map(func(f): return [f.from, f.skills]) != [["2-0", {"rage": 8, "corrode": 4}]]:
		_failures.append("[unit-events] 鹦鹉（觉醒）获得两份应只记一条、之后是狂暴8、腐蚀4，实际 %s" % [copies])


## 觉醒牌的特殊技能文字和设计表"觉醒"页的一样：tests/cases/awakened_texts.json 由 just awaken 和设计表一起生成
func _test_awakened_text() -> void:
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/cases/awakened_texts.json"))
	if expected.keys() != CardDB.all_awakened().keys():
		_failures.append("[awakened-text] awakened_texts.json 和觉醒牌对不上，重跑 just awaken")
	for id in CardDB.all_awakened():
		var text = load_card.special_skill_text(CardDB.card(id).get("special_skills"))
		if (text if text != null else "") != expected.get(id):
			_failures.append("[awakened-text] %s 的卡面是「%s」，设计表是「%s」" % [id, text, expected.get(id)])


## 觉醒后变了什么（细看面板用）：只写数值的变化，原卡、觉醒牌的 id 一样；装备没有
func _test_awakening_changes() -> void:
	var cases := {
		"soldier": ["战斗力 3 → 6"],
		"paladin_awakened": ["战斗力 9 → 18", "庇护 1 → 2"],
		"forest_archer": ["自身腐蚀多结算一次 → 两次"],
		"spider_lily": ["下两位 → 下四位"],
		"star_mage": ["自身战斗力 +3 → +6"],
		"clockwork_witch": ["从装备获得的战斗力和基础技能数值变为 3 → 4 倍"],
		"envoy": ["神佑 1 → 2"],
		"iron_sword": [],
	}
	for id in cases:
		if load_card.awakening_changes(id) != cases[id]:
			_failures.append("[awakening-changes] %s 应是 %s，实际 %s" % [id, cases[id], load_card.awakening_changes(id)])


## 卡面文字：带时机的特殊技能、描述型特殊技能、按结算顺序排列
func _test_skill_text() -> void:
	var cases := [
		[load_card.special_skill_text({"lethal": null, "awaken": {"timings": ["pre_battle"]}}), "战前：唤醒；致命"],
		[load_card.special_skill_text({"awaken": {"timings": ["pre_battle", "on_enter"]}}), "战前、入场：唤醒"],
		[load_card.special_skill_text({"on_trigger_gain": {"skill": "rally", "amount": 2}}), "己方角色触发集结时，自身战斗力 +2"],
		[load_card.special_skill_text({"on_resolve_bonus": {"skill": "corrode", "amount": 2}, "sturdy": 4}), "坚固4；己方角色结算腐蚀时，伤害 +2"],
		[load_card.special_skill_text({"bless": {"timings": ["on_enter"], "amount": 2}}), "入场：神佑2"],
		[load_card.special_skill_text({"immune_lethal": null, "sturdy": 2}), "坚固2；免疫致命"],
		[load_card.special_skill_text({"extra_resolve": {"scope": "self", "skill": "corrode"}}), "自身腐蚀多结算一次"],
		[load_card.special_skill_text({"extra_round": {"scope": "allies", "timing": "on_enter"}}), "己方入场多触发一轮"],
		[load_card.special_skill_text({"extra_round": {"scope": "first", "timing": "pre_battle"}}), "开战时位于己方第 1 位的角色，战前多触发一轮"],
		[load_card.special_skill_text({"grant": {"timings": ["pre_battle"], "target": "next", "skill": "lethal", "amount": null}}), "战前：下一位角色获得致命"],
		[load_card.special_skill_text({"grant": {"timings": ["on_enter"], "target": "allies", "skill": "rally", "amount": 1}}), "入场：己方全体获得集结1"],
		[load_card.special_skill_text({"clear_skills": {"timings": ["on_enter", "on_engage"], "target": "enemy_first_two"}}), "入场、交战：清除对方前两位的基础技能"],
		[load_card.special_skill_text({"raise_skills": {"timings": ["on_enter"], "skill": "any", "amount": 2}}), "入场：己方全体的基础技能数值 +2"],
		[load_card.special_skill_text({"on_resolve_gain": {"skill": "any", "amount": 2}}), "己方角色结算基础技能时，自身战斗力 +2"],
		[load_card.special_skill_text({"on_enemy_resolve_gain_all": {"skill": "any", "amount": 1}}), "对方角色结算基础技能时，己方全体战斗力 +1"],
		[load_card.special_skill_text({"on_trigger_boost": {"skill": "rally", "amount": 2}}), "己方角色触发集结时，该角色战斗力 +2"],
		[load_card.special_skill_text({"on_trigger_raise": {"skill": "corrode", "amount": 1}}), "己方角色触发腐蚀后，己方全体的腐蚀值 +1"],
		[load_card.special_skill_text({"lethal": null, "on_trigger_gain": {"skill": "corrode", "amount": 4}}), "致命；己方角色触发腐蚀时，自身战斗力 +4"],
		[load_card.special_skill_text({"double_skills": null}), "自身的基础技能数值和开战时的战斗力翻倍"],
		[load_card.special_skill_text({"equipment_times": {"amount": 3}}), "从装备获得的战斗力和基础技能数值变为 3 倍"],
		[load_card.special_skill_text({"copy_skills": {"timings": ["pre_battle", "on_enter"]}}), "战前、入场：额外获得一份对方交战位的基础技能"],
		[load_card.special_skill_text({"gain_skill_sum": {"timings": ["on_enter"]}}), "入场：自身战斗力 + 己方全体基础技能数值之和"],
		[load_card.special_skill_text({"gain_all_if_outnumbered": {"timings": ["on_enter"], "amount": 15}}), "入场：对方角色多于己方时，己方全体战斗力 +15"],
		[load_card.special_skill_text({"lethal": null, "execute": {"timings": ["on_enter"]}}), "致命；入场：对方交战位战斗力高于自身时，对其造成致命伤害"],
		[load_card.special_skill_text({"shelter": 1, "halve_pre_battle_damage": null}), "庇护1；战前时点受到的伤害减半"],
		[load_card.special_skill_text({"halve_noncombat_damage": null}), "受到的非战斗伤害减半"],
		[load_card.special_skill_text({"extra_round": {"scope": "self_and_second", "timing": "pre_battle"}}), "自身和开战时位于己方第 2 位的角色，战前多触发一轮"],
		[load_card.special_skill_text({"extra_round": {"scope": "self_and_front", "timing": "on_engage"}}), "自身和前一位，交战多触发一轮"],
		[load_card.special_skill_text({"sturdy": 4, "grant": {"timings": ["on_engage"], "target": "self", "skill": "sturdy", "amount": 1}}), "坚固4；交战：自身获得坚固1"],
		[load_card.special_skill_text({"grant": {"timings": ["pre_battle"], "target": "next_two", "skill": "lethal", "amount": null}}), "战前：下两位获得致命"],
		[load_card.base_skill_text({"corrode": 1, "support": 3, "rage": 2}), "狂暴2、支援3、腐蚀1"],
		[load_card.special_skill_text({"wealth": {"timings": ["on_enter"], "amount": 2}}), "入场：财富2"],
		[load_card.special_skill_text({"shelter": 1, "sturdy": 4}), "坚固4；庇护1"],
	]
	for c in cases:
		if c[0] != c[1]:
			_failures.append("[unit-skill-text] 期望 %s，实际 %s" % [c[1], c[0]])


## 飘字一加进场景树就摆在跟着的卡上，不能等到下一帧的 _process（否则会在左上角闪一下）
func _test_badge_placed() -> void:
	var card := Node2D.new()
	card.position = Vector2(600, 400)
	var badge := FloatBadge.skill("rage", 2)
	badge.card = card
	root.add_child(card)
	root.add_child(badge)
	if badge.position.distance_to(card.position) > 100:
		_failures.append("[unit-badge] 飘字加进来时应在卡上（%s 附近），实际在 %s" % [card.position, badge.position])
	badge.free()
	card.free()


## 战斗中的特殊技能栏：庇护被消耗还有剩余时显示新的层数（标紫），用完就移除，不显示"庇护0"
func _test_live_specials() -> void:
	var face := CardFace.new()
	face.show_cards("t_shelter_3", "")
	face.start_live(BattleSim.new([["t_shelter_3", ""]], [["t_pixie", ""]]).fields[1][0].describe())
	face.set_specials({"shelter": 1})
	var parts := face._special_parts()
	if parts.size() != 1 or parts[0][0] != "庇护1" or parts[0][2] != CardFace.CHANGED_SPECIAL:
		_failures.append("[unit-live-specials] 庇护剩 1 层应显示紫色的庇护1，实际 %s" % [parts])
	face.set_specials({})
	if not face._special_parts().is_empty():
		_failures.append("[unit-live-specials] 庇护用完应移除，实际 %s" % [face._special_parts()])
	face.free()
	# 基础技能和卡面印的比：带千机之匣的开局就标紫
	face = CardFace.new()
	face.show_cards("t_tiger_man", "t_clockwork_box")
	face.start_live(BattleSim.new([["t_tiger_man", "t_clockwork_box"]], [["t_pixie", ""]]).fields[1][0].describe())
	var chips := face._chips(face.live.base_skills, face._origin.base_skills)
	if chips.map(func(chip): return [chip[1], chip[3]]) != [["4", true], ["2", true]]:
		_failures.append("[unit-live-specials] 带千机之匣的虎人开局应显示紫色的狂暴4、集结2，实际 %s" % [chips])
	face.free()


## 回放检查：战斗场景最后显示的局面和 BattleSim 的结果一致。
## 覆盖动画播完、僵持压缩、动画中途跳过三种情况（高速播放）
func _run_replay_checks() -> void:
	var cases := [
		["animated", [["tiger_man", "lionheart"], ["fairy", ""]], [["porcupine", "holy_shield"], ["paladin", ""]], -1],
		["stalemate", [["angel", "riot_helmet"]], [["angel", "riot_helmet"]], -1],
		["skip-midway", [["soldier", ""], ["soldier", ""], ["tiger", "holy_water"]], [["sludge", "thorns"], ["shield_guard", ""]], 30],
		["mechanics", [["wisp", ""], ["fey_tiger", ""], ["mimic", ""], ["butterfly", ""], ["pixie", "hollow"]],
			[["captain", ""], ["toad", ""], ["soldier", ""], ["tiger", "flash_orb"], ["paladin", ""]], -1],
		# 下面三条要出现列出的机制（正式卡调数值后可能不再出现，届时换阵容）
		["mechanics-2", [["pure_sage", ""], ["high_priest", ""], ["knight_king", ""], ["ninja", ""], ["forest_archer", ""]],
			[["king_cobra", "golden_sword"], ["panda_hero", ""], ["envoy", ""], ["dream_mushroom", ""]], -1,
			["round", "assist", "grant", "again", "immune"]],
		["mechanics-3", [["shaman", ""], ["chanter", ""], ["alchemist", ""], ["arbiter", ""]],
			[["vulture", ""], ["parrot", ""], ["tumbleweed", ""], ["medusa", ""], ["swamp_king", ""], ["soldier", ""]], -1,
			["copy", "clear", "raise", "raise@beat", "grant", "damage_half_strength", "gain_skill_sum", "gain_all_if_outnumbered"]],
		# 数值校正加的新机制
		["mechanics-4", [["forest_archer", ""], ["soldier", "yata_mirror"], ["captain", ""], ["star_mage", ""], ["pure_sage", ""],
				["tiger", "tiger_tail_whip"], ["arbiter", ""]],
			[["snow_yak", ""], ["king_cobra", ""], ["forest_archer", ""], ["king_cobra", "iron_sword"], ["king_cobra", ""],
				["white_wolf_king", "iron_sword"], ["tiger", "legion_shield"]], -1,
			["on_trigger_boost", "on_resolve_gain", "on_enemy_resolve_gain_all", "gain_all_if_outnumbered", "execute", "execute@immune", "halved", "round"]],
		# 觉醒牌：多结算两次、多触发两轮、下四位获得、清除对方前四位
		["awakened", [["forest_archer_awakened", ""], ["spider_lily_awakened", ""], ["tiger", ""], ["tiger", ""], ["soldier", ""], ["pixie", ""]],
			[["medusa_awakened", ""], ["panda_hero_awakened", ""], ["tiger", ""], ["soldier", ""]], -1,
			["again-twice", "round-twice", "grant-four", "clear_skills-four"]],
		# 财富：战前、入场、交战三种时机，角色和装备都有
		["wealth", [["mimic", ""], ["golden_elf", "clover"], ["leopard", "necklace"]], [["soldier", "ring"], ["tiger", ""], ["fortune_god", ""]], -1,
			["wealth"]],
	]
	for c in cases:
		if c.size() > 4:
			var seen := _event_marks(BattleSim.simulate(c[1], c[2]).events)
			for mark in c[4]:
				if mark not in seen:
					_failures.append("[replay-%s] 阵容里没有出现 %s，换一个阵容" % [c[0], mark])
	for c in cases:
		global_var.battle_card_list_1 = c[1].map(func(u): return u[0])
		global_var.battle_equip_list_1 = c[1].map(func(u): return u[1])
		global_var.battle_card_list_2 = c[2].map(func(u): return u[0])
		global_var.battle_equip_list_2 = c[2].map(func(u): return u[1])
		var scene: Node = load("res://scenes/battle/battle.tscn").instantiate()
		root.add_child(scene)
		var battle_manager: Node = scene.get_node("battle_manager")
		battle_manager.battle_speed = 1000.0
		battle_manager._on_start_battle_pressed_battle()
		if c[3] >= 0:
			await _frames(c[3])
			battle_manager._on_skip_button_pressed()
		while battle_manager.winner == 0:
			await process_frame
		if c[3] >= 0 and not battle_manager.have_been_skipped:
			_failures.append("[replay-%s] 战斗在跳过之前就播完了，没测到中途跳过" % c[0])
		_check_replay(battle_manager, "replay-" + c[0])
		# 结束（含跳过）后不留下飘字和亮起的技能方块、特殊技能栏
		await process_frame
		var lit: Array = (battle_manager.player_battle_fields[1] + battle_manager.player_battle_fields[2]).filter(
			func(card): return card.face.firing_skill != "" or card.face.firing_special)
		if scene.get_node("badges").get_child_count() > 0 or not lit.is_empty():
			_failures.append("[replay-%s] 结束后还有飘字或亮起的卡" % c[0])
		scene.free()
	await _check_skip_keeps_shelter()
	_check_measuring(cases[-1])
	print("回放检查：%d 条" % (cases.size() + 2))


## 设置和进度存档：读写往返、不合法的值、备份恢复、新版本只读
func _run_save_tests() -> void:
	var fail := func(label: String, message: String) -> void: _failures.append("[save-%s] %s" % [label, message])
	GameSettings.speed = 0.5
	GameSettings.compact = true
	GameSettings.dev_mode = true
	GameSettings.save()
	GameSettings.load()
	if GameSettings.speed != 0.5 or not GameSettings.compact or not GameSettings.dev_mode:
		fail.call("settings", "读写往返应是 0.5×、打开、打开，实际 %s×、%s、%s" % [GameSettings.speed, GameSettings.compact, GameSettings.dev_mode])
	_write(GameSettings.path, "[battle]\nspeed=3\n[board]\ncompact=\"yes\"\n[dev]\ndev_mode=1\n")
	GameSettings.load()
	if GameSettings.speed != 1.0 or GameSettings.compact or GameSettings.dev_mode:
		fail.call("settings", "不合法的值应该用默认值，实际 %s×、%s、%s" % [GameSettings.speed, GameSettings.compact, GameSettings.dev_mode])

	var path := SaveData.path
	SaveData.load()
	if SaveData.notice or SaveData.is_cleared("boar_rush"):
		fail.call("empty", "没有存档时应是空进度、没有通知")
	SaveData.mark_cleared("boar_rush")
	var first: String = _read_json(path).levels.boar_rush.first_cleared
	SaveData.load()
	SaveData.mark_cleared("boar_rush")
	if not SaveData.is_cleared("boar_rush") or SaveData.is_cleared("tiger_gale") or _read_json(path).levels.boar_rush.first_cleared != first:
		fail.call("round-trip", "读写往返后应只有 boar_rush 通关，第一次通关的时间不变")
	SaveData.mark_cleared("tiger_gale")  # 备份是写入前的：只有 boar_rush

	# 正式文件坏了：用备份恢复，坏文件改名为 .broken；之后再写入，备份不被坏文件覆盖
	_write(path, "{\"version\": 1, \"levels\": ")
	SaveData.load()
	if SaveData.notice != "ui.save.restored" or not SaveData.is_cleared("boar_rush") or SaveData.is_cleared("tiger_gale"):
		fail.call("restore", "应该用备份恢复（只有 boar_rush），通知 %s" % SaveData.notice)
	if FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".broken"):
		fail.call("restore", "坏的存档应改名为 .broken")
	SaveData.mark_cleared("tiger_gale")
	if _read_json(path + ".bak").levels.keys() != ["boar_rush"] or _read_json(path).levels.size() != 2:
		fail.call("restore", "恢复后再写入，备份应保持原样")

	# 备份也坏了：从空进度开始
	_write(path, "not json")
	_write(path + ".bak", "[]")
	SaveData.load()
	if SaveData.notice != "ui.save.reset" or SaveData.is_cleared("boar_rush"):
		fail.call("reset", "备份也坏了应从空进度开始，通知 %s" % SaveData.notice)

	# 比游戏新的版本：能读，但只读不写
	var newer := "{\"version\": 2, \"levels\": {\"boar_rush\": {\"cleared\": true}}, \"coins\": 5}"
	_write(path, newer)
	SaveData.load()
	if SaveData.notice != "ui.save.newer" or not SaveData.read_only or not SaveData.is_cleared("boar_rush"):
		fail.call("newer", "新版本的存档应该能读、只读，通知 %s" % SaveData.notice)
	SaveData.mark_cleared("tiger_gale")
	SaveData.clear_levels()
	if FileAccess.get_file_as_string(path) != newer:
		fail.call("newer", "新版本的存档不应被改写")

	_remove_test_files()
	GameSettings.load()
	SaveData.load()
	print("存档测试：6 组")


func _write(path: String, text: String) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func _read_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## 清空这个进程的临时目录（设置、进度、一局的存档、对局记录）
func _remove_test_files() -> void:
	TestFiles.reset()


## 测回放时长（cli/replay_time.gd）：不真的等，一次播完，记下时长和每个时点；最后的局面照样和 BattleSim 一致
func _check_measuring(c: Array) -> void:
	global_var.battle_card_list_1 = c[1].map(func(u): return u[0])
	global_var.battle_equip_list_1 = c[1].map(func(u): return u[1])
	global_var.battle_card_list_2 = c[2].map(func(u): return u[0])
	global_var.battle_equip_list_2 = c[2].map(func(u): return u[1])
	var scene: Node = load("res://scenes/battle/battle.tscn").instantiate()
	root.add_child(scene)
	var battle_manager: Node = scene.get_node("battle_manager")
	battle_manager.battle_speed = 1.0
	battle_manager.measuring = true
	battle_manager._on_start_battle_pressed_battle()
	var total := 0.0
	for key in battle_manager.measured:
		total += battle_manager.measured[key]
	var steps: float = battle_manager.measured_steps.reduce(func(sum, step): return sum + step[1], 0.0)
	if battle_manager.winner == 0 or total <= 0 or absf(steps + PACE_START - total) > 0.01:
		_failures.append("[replay-measuring] 测时长应一次播完、各时点加起来等于总时长：胜负 %s，总 %.2f，时点 %.2f" % [battle_manager.winner, total, steps])
	else:
		_check_replay(battle_manager, "replay-measuring")
	scene.free()


## 播放途中跳过：已经播放过的庇护消耗不能在最终局面里重复扣。
## 淤泥怪的腐蚀和交战各消耗一层，庇护3 最后剩 1
func _check_skip_keeps_shelter() -> void:
	global_var.battle_card_list_1 = ["t_sludge"]
	global_var.battle_equip_list_1 = [""]
	global_var.battle_card_list_2 = ["t_shelter_3"]
	global_var.battle_equip_list_2 = [""]
	var scene: Node = load("res://scenes/battle/battle.tscn").instantiate()
	root.add_child(scene)
	var battle_manager: Node = scene.get_node("battle_manager")
	for e in battle_manager._result.events:
		var played: Array = e.get("effects", []).filter(func(f): return f.kind == "damage" and f.shelter)
		if not played.is_empty():
			battle_manager.apply_effect(played[0])  # 相当于播放到第一次庇护消耗
			break
	battle_manager.have_been_skipped = true
	battle_manager.show_final_state()
	var shown: String = load_card.special_skill_text(battle_manager.player_battle_fields[2][0].face.live.special_skills)
	if shown != "庇护1":
		_failures.append("[replay-skip-shelter] 跳过后应显示庇护1，实际 %s" % shown)
	scene.free()


## 场景里显示的胜负和双方幸存单位的战力，应与 BattleSim 的结果一致
func _check_replay(battle_manager: Node, label: String) -> void:
	var lineups := {1: [], 2: []}
	for side in [1, 2]:
		var cards: Array = global_var.battle_card_list_1 if side == 1 else global_var.battle_card_list_2
		var equips: Array = global_var.battle_equip_list_1 if side == 1 else global_var.battle_equip_list_2
		for n in cards.size():
			lineups[side].append([cards[n], equips[n]])
	var expected := Harness.run(lineups[1], lineups[2])
	var shown := {"winner": battle_manager.winner}
	for side in [1, 2]:
		shown["p%d" % side] = battle_manager.player_battle_fields[side].map(func(card): return [card.card_id, card.face.live.strength])
	if not Harness.same(shown, expected):
		_failures.append("[%s] 场景显示 %s，BattleSim 结果 %s" % [label, shown, Harness.outcome(expected)])
	# 技能在战斗中会变（获得、清除、改数值、复制、庇护消耗）：幸存的卡显示的技能和 BattleSim 结束时一样
	var sim := BattleSim.new(lineups[1], lineups[2])
	sim.run()
	for side in [1, 2]:
		var cards: Array = battle_manager.player_battle_fields[side]
		for n in mini(cards.size(), sim.fields[side].size()):
			var live: Dictionary = cards[n].face.live
			var unit = sim.fields[side][n]
			if live.base_skills != unit.base_skills or live.special_skills != unit.special_skills:
				_failures.append("[%s] %s 显示的技能 %s %s，BattleSim 是 %s %s" % [label, unit.uid, live.base_skills, live.special_skills,
					unit.base_skills, unit.special_skills])
	# 中间一带显示胜负（我方是下面一排，即 p2）
	var result: String = battle_manager.get_parent().get_node("%Result").text
	var word: String = tr({1: "ui.battle.lose", 2: "ui.battle.win", 3: "ui.battle.draw"}[expected.winner])
	if result != word:
		_failures.append("[%s] 应显示%s，实际 %s" % [label, word, result])
	# 点卡查看：大卡和场上的一样（当前战斗力）
	var survivors: Array = battle_manager.player_battle_fields[1] + battle_manager.player_battle_fields[2]
	if not survivors.is_empty():
		var detail: CardDetail = battle_manager.get_node("../cards").open_detail(survivors[0])
		var big: CardFace = detail.find_children("*", "CardFace", true, false)[0]
		if big.live.strength != survivors[0].face.live.strength:
			_failures.append("[%s] 点卡查看的战斗力 %s，场上 %s" % [label, big.live.strength, survivors[0].face.live.strength])
		detail.free()


func _run_smoke() -> void:
	# 启动时存档坏了：用备份恢复，主菜单弹一次通知
	_write(SaveData.path, "{")
	_write(SaveData.path + ".bak", JSON.stringify({"version": 1, "levels": {}}))
	var manager: Node = load("res://scenes/app/scene_manager.tscn").instantiate()
	root.add_child(manager)
	await _frames(2)
	var notices := manager.get_node("MenuScene").find_children("*", "Dialog", true, false)
	if notices.size() != 1:
		_failures.append("[smoke-save] 存档用备份恢复时主菜单应弹通知，实际 %d 个" % notices.size())
	for dialog in notices:
		dialog._close(true)

	# 设置：改默认速度，立刻保存；紧凑模式不在设置里（在齿轮菜单里）
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(2)
	var settings: Node = manager.current_scene
	settings.set_speed(0.5)
	GameSettings.load()
	if GameSettings.speed != 0.5 or not settings._speed_buttons[0.5].button_pressed:
		_failures.append("[smoke-settings] 改了设置应立刻保存，实际 %s×" % GameSettings.speed)
	if settings.has_method("set_compact"):
		_failures.append("[smoke-settings] 紧凑模式应只在齿轮菜单里")
	# 开发模式：默认关，切了立刻保存
	var dev: CheckButton = settings.find_child("DevMode", true, false)
	if dev == null or dev.button_pressed or GameSettings.dev_mode:
		_failures.append("[smoke-settings] 应有开发模式的开关，默认关")
	else:
		dev.button_pressed = true
		GameSettings.load()
		if not GameSettings.dev_mode:
			_failures.append("[smoke-settings] 打开开发模式应立刻保存")
		settings.set_dev_mode(false)
		GameSettings.load()
		if GameSettings.dev_mode or dev.button_pressed:
			_failures.append("[smoke-settings] 关掉开发模式应立刻保存")
	var version: Label = settings.find_child("Version", true, false)
	if GameVersion.number() == "" or version == null or not version.text.ends_with(" " + GameVersion.number()):
		_failures.append("[smoke-settings] 最下面应有一行版本号（项目设置里是 %s）" % GameVersion.number())
	settings._on_back_button_pressed()
	await _frames(2)

	# 科研模式：选卡、拖放规则；设置阵容 → 开始战斗 → 跳过 → 返回 → 主菜单
	# 紧凑模式只有一个值：在科研模式的菜单里打开，战斗里也是打开的；战斗里关掉，回到科研模式也是关的
	manager.get_node("MenuScene")._on_test_mode_pressed()
	await _frames(2)
	var sandbox: Node = manager.current_scene
	_expect_compact(sandbox, false, "进入科研模式（默认关）")
	await _check_sandbox(sandbox)
	for slot in [[1, 0, "tiger_man", "lionheart"], [2, 0, "porcupine", "holy_shield"], [2, 1, "fairy", ""]]:
		sandbox.set_unit(slot[0], slot[1], slot[2], slot[3])
	await _check_menu(manager, sandbox)
	await _check_battle_menu(manager, sandbox)
	_toggle_compact(sandbox)
	_expect_compact(sandbox, true, "在科研模式的菜单里打开")
	sandbox._on_start_battle_pressed()
	await _frames(2)
	var battle: Control = manager.get_node("main")
	var first_card: Node = battle.get_node("battle_manager").player_battle_fields[2][0]
	if not battle.compact or not first_card.face.compact:
		_failures.append("[smoke-compact] 科研模式里打开了紧凑模式，战斗也应是紧凑卡")
	_toggle_compact(battle)
	if battle.compact or first_card.face.compact:
		_failures.append("[smoke-compact] 战斗的菜单里关掉，应立刻换成完整卡")
	await _play_battle_and_return(manager)
	_expect_compact(sandbox, false, "战斗里关掉，回到科研模式")
	sandbox._on_back_button_pressed()
	await _frames(2)

	# 闯关（单人模式的选择框里点闯关）：展开关卡详情；第一关检查布阵交互规则；两关各布阵一次 → 开始战斗 → 返回
	await open_levels(manager)
	_check_level_select(manager.current_scene)
	manager.current_scene.enter_level(LevelDB.all().keys()[0])
	await create_timer(0.3).timeout  # 等手牌入场动画
	await _check_lineup_rules(manager)
	await _check_setup_detail(manager.current_scene)
	_check_hand(manager.current_scene)
	await _check_hover(manager.current_scene)
	manager.current_scene._on_back_button_pressed()
	await _frames(2)
	# 紧凑模式是记住的值；在布阵的菜单里切换，打完回来还是切过的；赢了才记通关（WINNING 里的关用能赢的摆法）
	for level_id in LevelDB.all():
		manager.current_scene.enter_level(level_id)
		await create_timer(0.3).timeout
		var setup: Node = manager.current_scene
		_expect_compact(setup, GameSettings.compact, "进入构筑阶段")
		var column: Rect2 = setup.get_node("RightColumn").get_rect()
		if setup.get_node("player_hand")._top < column.end.y:
			_failures.append("[smoke-layout] 紧凑模式下手牌（顶边 %d）压住了右列（底边 %d）" % [setup.get_node("player_hand")._top, column.end.y])
		var slots: Array = setup.get_node("player_card_slots").get_children()
		if WINNING.has(level_id):
			for i in WINNING[level_id].size():
				for id in WINNING[level_id][i]:
					if id:
						_drag(setup, _hand_card(setup, id), slots[i])
		else:
			var hand: Array = setup.get_node("player_hand").player_hand.duplicate()
			var chars := hand.filter(func(card): return card.card_id != "")
			for i in chars.size():
				_drag(setup, chars[i], slots[i])
		_toggle_compact(setup)
		var compact_now := GameSettings.compact
		setup._on_start_battle_pressed()
		var winner: int = await _play_battle_and_return(manager)
		_expect_compact(setup, compact_now, "从战斗回到构筑阶段")
		if SaveData.is_cleared(level_id) != (winner == 2):
			_failures.append("[smoke-records] %s：胜负 %d，通关记录 %s" % [level_id, winner, SaveData.is_cleared(level_id)])
		setup._on_back_button_pressed()
		await _frames(2)
	if not SaveData.is_cleared(WINNING.keys()[0]):
		_failures.append("[smoke-records] 打赢了应记通关")
	_check_cleared_tiles(manager.current_scene, "打完之后")
	manager.current_scene._on_back_button_pressed()
	await _frames(2)

	# 设置：清除闯关记录（确认框点"确定"），关卡选择不再显示已通关
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(2)
	settings = manager.current_scene
	settings.clear_records()
	await _frames(1)
	var dialogs := settings.find_children("*", "Dialog", true, false)
	if dialogs.size() == 1:
		dialogs[0]._close(true)
	else:
		_failures.append("[smoke-settings] 清除闯关记录应弹确认框")
	await _frames(1)
	if LevelDB.all().keys().any(func(id): return SaveData.is_cleared(id)) or not settings._clear.disabled:
		_failures.append("[smoke-settings] 清除后不应还有通关记录")
	settings._on_back_button_pressed()
	await _frames(2)
	await open_levels(manager)
	_check_cleared_tiles(manager.current_scene, "清除之后")
	manager.current_scene._on_back_button_pressed()
	await _frames(2)
	for box in manager.find_children("*", "SoloSelect", true, false):
		box.close()
	await _frames(1)

	# 图鉴：筛选、排序、点卡放大、快看
	manager.get_node("MenuScene")._on_book_mode_pressed()
	await _frames(2)
	_check_book(manager.current_scene)
	await _check_peek(manager.current_scene._peek)
	await _check_detail(manager.current_scene)
	var book_menu: GameMenu = manager.current_scene.open_menu()
	var book_items: Array = book_menu.find_children("*", "UiButton", true, false).map(func(b): return b.text)
	if book_items != ["ui.game_menu.continue", "ui.menu.settings", "ui.common.back"]:
		_failures.append("[smoke-menu] 图鉴的菜单应没有紧凑模式，实际 %s" % [book_items])
	book_menu.close()
	await _frames(2)
	manager.current_scene._on_back_button_pressed()
	await _frames(2)

	# 冒险模式：备战页面的商店那一半、一局的流程
	_failures.append_array(await ShopPageTests.new(self).run(manager))
	await _frames(2)
	_failures.append_array(await AdventurePageTests.new(self).run_all(manager))
	await _frames(2)
	# 主菜单、单人模式的选择框、对局记录的页面
	_failures.append_array(await RecordsPageTests.new(self).run_all(manager))
	await _frames(2)
	# 调试工具：调试控制台、对局记录里的调试标记
	_failures.append_array(await DebugPageTests.new(self).run_all(manager))
	await _frames(2)

	await _check_safe_area()
	manager.free()
	print("冒烟流程：完成")


## 科研模式：放卡（角色替换角色、装备装到角色身上），拖动的区域和动作名、互换、拖到选卡区移除、空白处放回，点卡打开细看面板，交换双方、清空
func _check_sandbox(sandbox: Node) -> void:
	var expect := func(label: String, side: int, index: int, unit: Array) -> void:
		if sandbox.lineups[side][index] != unit:
			_failures.append("[smoke-sandbox] %s：%s 第 %d 位应是 %s，实际 %s" % [label, side, index + 1, unit, sandbox.lineups[side][index]])
	# 右列不压住选卡区，紧凑模式开和关都检查
	for compact in [false, true]:
		GameSettings.compact = compact
		sandbox._layout()
		var column: Rect2 = sandbox.get_node("RightColumn").get_rect()
		if column.end.y > sandbox.get_node("Picker").position.y:
			_failures.append("[smoke-layout] 科研模式%s：右列（底边 %d）压住了选卡区（顶边 %d）" % ["紧凑模式" if compact else "", column.end.y, sandbox.get_node("Picker").position.y])
	GameSettings.compact = false
	sandbox._layout()
	# 没有"选中的卡位"了：卡位没有选中的样子，选卡区右上角是"我方 / 对方"
	if sandbox._slots[2][0].get("selected") != null:
		_failures.append("[smoke-sandbox] 卡位不应再有选中的样子")
	sandbox.place(2, 0, "tiger")
	expect.call("放角色", 2, 0, ["tiger", ""])
	sandbox.place(2, 0, "iron_sword")
	expect.call("放装备", 2, 0, ["tiger", "iron_sword"])
	sandbox.place(2, 0, "soldier")
	expect.call("换角色，装备保留", 2, 0, ["soldier", "iron_sword"])
	sandbox.place(2, 1, "holy_shield")
	expect.call("空卡位不能放装备", 2, 1, [])
	# 种族只筛角色：勾了种族再切到装备页，装备照常显示；切回角色页种族筛选还在
	var picker: CardPicker = sandbox.get_node("Picker")
	var shown := func() -> Array: return picker._cells.keys().filter(func(id): return picker._cells[id].visible)
	picker._toggle_race("beast")
	picker.set_tab("equipment")
	if shown.call().size() != CardDB.ids("equipment").size():
		_failures.append("[smoke-sandbox] 勾了种族后切到装备页，应显示全部 %d 件装备，实际 %d 件" % [CardDB.ids("equipment").size(), shown.call().size()])
	picker.set_tab("character")
	if not shown.call().all(func(id): return "beast" in CardDB.card(id).get("races", [])):
		_failures.append("[smoke-sandbox] 切回角色页后应只显示动物")
	picker._toggle_race("beast")
	var board: Node = sandbox.get_node("board")
	var slots: Dictionary = sandbox._slots
	var all_slots: Array = slots[1] + slots[2]
	var picker_point: Vector2 = picker.get_global_rect().position + picker.size * Vector2(0.3, 0.5)
	var blank := Vector2(sandbox.size.x - 20, slots[2][0].global_position.y)
	# 拖动：从选卡区拖出的卡一按下就开始拖动，不留影子（原卡还在选卡区）；角色是空卡位"上场"、有人的"替换"，双方都可以
	board.start_drag_new("soldier")
	if board.layer == null or board.card_being_dragged.visible:
		_failures.append("[smoke-sandbox] 从选卡区拖出：应一按下就开始拖动，不留影子")
	var labels := {}
	for i in all_slots.size():
		labels[i] = "ui.drop.replace" if i == 7 else "ui.drop.deploy"
	_expect_zones(board, all_slots, labels, "科研：拖选卡区的角色")
	board.drag_to(blank)
	board.finish_drag()
	expect.call("选卡区的卡松在空白处作废", 2, 1, [])
	board.start_drag_new("holy_shield")
	_expect_zones(board, all_slots, {7: "ui.drop.equip"}, "科研：拖选卡区的装备（只有有角色的卡位）")
	board.drag_to(slots[2][0].global_position)
	board.finish_drag()
	expect.call("选卡区的装备拖到角色身上：换装备", 2, 0, ["soldier", "holy_shield"])
	board.start_drag_new("tiger")
	board.drag_to(slots[2][0].global_position)
	board.finish_drag()
	expect.call("选卡区的角色拖到有人的卡位：替换，装备保留", 2, 0, ["tiger", "holy_shield"])
	sandbox.set_unit(2, 0, "soldier", "iron_sword")
	# 场上的卡：别的卡位"移到这里"、"互换"，选卡区那一排"移除"；松在空白处放回原处
	board.start_drag(slots[2][0].card_in_slot)
	board.drag_to(slots[1][3].global_position)
	labels = {"remove": "ui.drop.remove"}
	for i in all_slots.size():
		if i != 7:
			labels[i] = "ui.drop.move"
	_expect_zones(board, all_slots, labels, "科研：拖场上的卡")
	board.finish_drag()
	expect.call("拖到对方空卡位", 1, 3, ["soldier", "iron_sword"])
	expect.call("原来的卡位空了", 2, 0, [])
	sandbox.set_unit(2, 0, "paladin")
	board.start_drag(slots[2][0].card_in_slot)
	board.drag_to(slots[1][3].global_position)
	board.finish_drag()
	expect.call("互换", 2, 0, ["soldier", "iron_sword"])
	expect.call("互换", 1, 3, ["paladin", ""])
	board.start_drag(slots[1][3].card_in_slot)
	board.drag_to(blank)
	board.finish_drag()
	expect.call("松在空白处放回原处", 1, 3, ["paladin", ""])
	board.start_drag(slots[1][3].card_in_slot)
	board.drag_to(picker_point)
	if board.layer.hot.get("style") != "remove":
		_failures.append("[smoke-sandbox] 拖到选卡区那一排应是“移除”")
	board.finish_drag()
	expect.call("拖到选卡区移除", 1, 3, [])
	# 点选卡区的卡：细看面板，没有按钮
	picker.tapped.emit("tiger")
	var details := sandbox.find_children("*", "CardDetail", true, false)
	if details.size() != 1 or details[0].card_id != "tiger" or not details[0].find_children("*", "UiButton", true, false).is_empty():
		_failures.append("[smoke-sandbox] 点选卡区的卡应打开没有按钮的细看面板")
	# 右上角的"我方 / 对方"是一个按钮：点一下换到另一方，再点换回来
	picker.side_toggle.pressed.emit()
	var flipped := [picker.side, picker.side_toggle.side]
	picker.side_toggle.pressed.emit()
	if flipped != [1, 1] or picker.side != 2 or picker.side_toggle.side != 2:
		_failures.append("[smoke-sandbox] 点“我方 / 对方”应换到另一方、再点换回来，实际 %s → %s" % [flipped, picker.side])
	# 双击选卡区的角色：放到右上角选的一方的第一个空卡位；切到对方就放到对方；装备、右键打开的面板双击没有作用
	_second_tap(details[0])
	expect.call("双击选卡区的角色", 2, 1, ["tiger", ""])
	picker.set_side(1)
	_second_tap(sandbox.open_picker_detail("toad", true))
	expect.call("切到对方再双击", 1, 0, ["toad", ""])
	var equip_detail: CardDetail = sandbox.open_picker_detail("iron_sword", true)
	_second_tap(equip_detail)
	var right_detail: CardDetail = sandbox.open_picker_detail("tiger")
	_second_tap(right_detail)
	if equip_detail.is_queued_for_deletion() or right_detail.is_queued_for_deletion() or sandbox.lineups[1][1] != []:
		_failures.append("[smoke-sandbox] 双击装备、右键打开的面板应没有作用")
	for detail in [equip_detail, right_detail]:
		detail.free()
	picker.set_side(2)
	sandbox.set_unit(2, 1, "")
	sandbox.set_unit(1, 0, "")
	await _frames(1)
	# 点场上的卡：直接打开细看面板（设为觉醒版、卸下装备、移除）
	board.start_drag(slots[2][0].card_in_slot)
	board.finish_drag()
	details = sandbox.find_children("*", "CardDetail", true, false)
	var actions: Array = details[0].find_children("*", "UiButton", true, false).map(func(b): return b.text) if details.size() == 1 else []
	if actions != ["ui.sandbox.set_awakened", "ui.sandbox.unequip", "ui.sandbox.remove"]:
		_failures.append("[smoke-sandbox] 点场上的卡应打开面板（设为觉醒版、卸下装备、移除），实际 %s" % [actions])
	else:
		# 设为觉醒版：直接换这一位，装备、位置不变；再点开是"设为原版"；卸下装备照常
		var press := func(detail: Node, text: String) -> void:
			detail.find_children("*", "UiButton", true, false).filter(func(button): return button.text == text)[0].pressed.emit()
		press.call(details[0], "ui.sandbox.set_awakened")
		expect.call("面板里设为觉醒版", 2, 0, ["soldier_awakened", "iron_sword"])
		await _frames(1)
		board.start_drag(slots[2][0].card_in_slot)
		board.finish_drag()
		details = sandbox.find_children("*", "CardDetail", true, false)
		actions = details[0].find_children("*", "UiButton", true, false).map(func(button): return button.text) if details.size() == 1 else []
		if actions != ["ui.sandbox.set_original", "ui.sandbox.unequip", "ui.sandbox.remove"]:
			_failures.append("[smoke-sandbox] 觉醒牌的面板应是设为原版、卸下装备、移除，实际 %s" % [actions])
		else:
			press.call(details[0], "ui.sandbox.unequip")
			expect.call("面板里卸下装备", 2, 0, ["soldier_awakened", ""])
		sandbox.set_unit(2, 0, "soldier", "iron_sword")
	sandbox.swap_sides()
	expect.call("交换双方", 1, 0, ["soldier", "iron_sword"])
	sandbox._on_start_battle_pressed()
	await _frames(2)
	if not sandbox.find_children("*", "Dialog", true, false).is_empty():
		for dialog in sandbox.find_children("*", "Dialog", true, false):
			dialog.queue_free()
	else:
		_failures.append("[smoke-sandbox] 我方没有角色时应该提示")
	sandbox.clear_all()
	expect.call("清空全部", 1, 0, [])
	await _check_picker_awakened(sandbox)
	await _check_lineup_code(sandbox)


## 选卡区的"觉醒"勾选块：角色都显示觉醒版，点开、双击、拖出来的都是觉醒牌；装备不变，装备页没有勾选块；关掉换回原版
func _check_picker_awakened(sandbox: Node) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-awakened] " + text)
	var picker: CardPicker = sandbox.get_node("Picker")
	var board: Node = sandbox.get_node("board")
	var slots: Dictionary = sandbox._slots
	picker.set_side(2)
	picker.awakened_toggle.button_pressed = true
	var cell := picker.cell("soldier")
	if not picker.awakened or cell.get_child(0)._character.get("id") != "soldier_awakened" or picker.cell("iron_sword").get_child(0)._equipment.get("id") != "iron_sword":
		fail.call("切到觉醒后选卡区的角色应显示觉醒版，装备不变")
	# 点一下：细看面板是觉醒版；双击放上去的是觉醒牌
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.global_position = cell.get_global_rect().get_center()
	cell.gui_input.emit(click)
	var up: InputEventMouseButton = click.duplicate()
	up.pressed = false
	cell.gui_input.emit(up)
	var details := sandbox.find_children("*", "CardDetail", true, false)
	if details.size() != 1 or details[0].card_id != "soldier_awakened":
		fail.call("切到觉醒后点选卡区的角色应打开觉醒版的面板")
	else:
		_second_tap(details[0])
		if sandbox.lineups[2][0] != ["soldier_awakened", ""]:
			fail.call("切到觉醒后双击放上去的应是觉醒牌，实际 %s" % [sandbox.lineups[2][0]])
	# 往上拖：拖出来的是觉醒牌，放到卡位上也是
	cell.gui_input.emit(click)
	var motion := InputEventMouseMotion.new()
	motion.global_position = click.global_position + Vector2(0, -60)
	cell.gui_input.emit(motion)
	if board.card_being_dragged == null or board.card_being_dragged.get_meta("picked", "") != "soldier_awakened" \
			or board.card_being_dragged.face._character.get("id") != "soldier_awakened":
		fail.call("切到觉醒后从选卡区拖出来的应是觉醒牌")
	else:
		board.drag_to(slots[2][1].global_position)
		board.finish_drag()
		if sandbox.lineups[2][1] != ["soldier_awakened", ""]:
			fail.call("拖到卡位上的应是觉醒牌，实际 %s" % [sandbox.lineups[2][1]])
	var drop: InputEventMouseButton = up.duplicate()
	drop.global_position = motion.global_position
	cell.gui_input.emit(drop)
	picker.set_tab("equipment")
	if picker.variant_toggle.visible:
		fail.call("装备页不应有觉醒勾选块")
	picker.set_tab("character")
	picker.awakened_toggle.button_pressed = false
	if cell.get_child(0)._character.get("id") != "soldier":
		fail.call("关掉觉醒应换回原版")
	sandbox.clear_all()
	await _frames(1)


## 科研模式的阵容码：打开时是选卡区右上角选的那一方；复制、清空、再导入，阵容和原来一样；导入到已有阵容的一方先确认；
## 带问题的文字：认不出的卡位空着，说明列在文本框下面；一个角色都认不出时不导入；切换一方；点框外、右上角的叉都能关闭
func _check_lineup_code(sandbox: Node) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-lineup-code] " + text)
	var dialogs := func(panel: Node) -> Array: return panel.find_children("*", "Dialog", true, false)
	var lineup := [["parrot", "lionheart"], ["soldier", ""], ["soldier", ""], ["clockwork_witch", "iron_sword"], [], [], []]
	sandbox.lineups[2] = lineup.duplicate(true)
	var picker: CardPicker = sandbox.get_node("Picker")
	picker.set_side(2)
	var panel: LineupCodePanel = sandbox.open_lineup_code()
	var code := panel.code
	if panel.side != 2 or code != "鹦鹉+狮心 / 士兵 / 士兵 / 千机魔女+铁剑":
		fail.call("打开时应是我方现在的阵容，实际第 %d 方：%s" % [panel.side, code])
	panel.close()
	sandbox.clear_all()
	panel = sandbox.open_lineup_code()
	if panel.code != "":
		fail.call("没有角色时文本框应是空的，实际 %s" % panel.code)
	panel.code = code
	panel.import_code()
	await _frames(1)
	if sandbox.lineups[2] != lineup:
		fail.call("复制、清空、再导入后应和原来一样，实际 %s" % [sandbox.lineups[2]])
	if is_instance_valid(panel):
		fail.call("没有问题时导入后应关掉面板")

	panel = sandbox.open_lineup_code()
	panel.code = "老虎/士宾/士兵"
	panel.import_code()
	if dialogs.call(panel).size() == 1:
		dialogs.call(panel)[0]._close(false)
	else:
		fail.call("导入到已有阵容的一方应先确认")
	await _frames(1)
	if sandbox.lineups[2] != lineup:
		fail.call("取消后阵容应不变")
	panel.import_code()
	for dialog in dialogs.call(panel):
		dialog._close(true)
	await _frames(1)
	var partial := [["tiger", ""], [], ["soldier", ""], [], [], [], []]
	if sandbox.lineups[2] != partial:
		fail.call("认不出的卡位应空着，实际 %s" % [sandbox.lineups[2]])
	if panel.code != "老虎 / 士兵" or panel._notes.text != tr("ui.lineup_code.unknown") % [2, "士宾"]:
		fail.call("导入后文本框应是标准写法、下面列出说明，实际 %s；%s" % [panel.code, panel._notes.text])

	panel.code = "你好"
	panel.import_code()
	if not dialogs.call(panel).is_empty() or sandbox.lineups[2] != partial:
		fail.call("一个角色都认不出时应不问、不导入")
	if panel._notes.text != "\n".join([tr("ui.lineup_code.nothing"), tr("ui.lineup_code.unknown") % [1, "你好"]]):
		fail.call("一个角色都认不出时应提示并列出不认识的名字，实际 %s" % panel._notes.text)

	panel.set_side(1)
	panel.code = code
	panel.import_code()
	await _frames(1)
	if sandbox.lineups[1] != lineup or sandbox.lineups[2] != partial:
		fail.call("切到对方导入，应只改对方")
	picker.set_side(1)
	panel = sandbox.open_lineup_code()
	if panel.side != 1 or panel.code != code:
		fail.call("选卡区切到对方时应打开对方，实际第 %d 方：%s" % [panel.side, panel.code])
	picker.set_side(2)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	panel._gui_input(click)
	await _frames(1)
	if is_instance_valid(panel):
		fail.call("点框外应关掉面板")
	panel = sandbox.open_lineup_code()
	panel._close.pressed.emit()
	await _frames(1)
	if is_instance_valid(panel):
		fail.call("点右上角的叉应关掉面板")
	sandbox.clear_all()


## 关卡选择：同时只展开一个关卡，详情里是它的敌方阵容
func _check_level_select(select: Node) -> void:
	var ids: Array = LevelDB.all().keys()
	for id in [ids[0], ids[-1]]:
		select.toggle_level(id)
		var portraits := select.find_children("*", "UnitPortrait", true, false)
		if portraits.size() != LevelDB.level(id).enemy.size():
			_failures.append("[smoke-levels] 展开 %s 应显示 %d 个敌方单位，实际 %d 个" % [id, LevelDB.level(id).enemy.size(), portraits.size()])
	# 点头像（按下又松开）：细看面板是这个单位（带装备的是合起来的）；点装备圈是单独的装备
	var portrait: UnitPortrait = select.find_children("*", "UnitPortrait", true, false).filter(func(u): return u.ring != null)[0]
	for target in [[portrait.head, portrait.card_id, portrait.equip_id], [portrait.ring, "", portrait.equip_id]]:
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			target[0].gui_input.emit(click)
		var details := select.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
		if details.size() != 1 or [details[0].card_id, details[0].equip_id] != [target[1], target[2]]:
			_failures.append("[smoke-levels] 点头像或装备圈应打开 %s" % [target.slice(1)])
		for detail in details:
			detail.close()
	select.toggle_level(ids[-1])
	if not select.find_children("*", "UnitPortrait", true, false).is_empty():
		_failures.append("[smoke-levels] 再点一次应该收起详情")


## 图鉴的筛选：组内满足任一，组间同时满足；排序；点卡放大
func _check_book(book: Node) -> void:
	# 布局：侧栏不被内容撑宽、不压住顶栏和网格；排序、重置筛选在网格的截断线以上
	var rail: Control = book.get_node("Rail")
	var scroll: Control = book.get_node("Scroll")
	if rail.get_rect().end.x > book.get_node("Head").position.x or rail.get_rect().end.x > scroll.position.x:
		_failures.append("[smoke-book] 侧栏宽 %d，压住了顶栏或网格" % rail.size.x)
	for button in [book.get_node("%Sort"), book.get_node("Head/Reset")]:
		if button.get_global_rect().end.y > scroll.global_position.y:
			_failures.append("[smoke-book] %s 的下边 %d 低于网格的截断线 %d" % [button.name, button.get_global_rect().end.y, scroll.global_position.y])
	var cards: Array = CardDB.all().values()
	var expect := func(label: String, filter: Callable) -> void:
		var count := cards.filter(filter).size()
		if book.shown.size() != count:
			_failures.append("[smoke-book] %s 应有 %d 张，实际 %d 张" % [label, count, book.shown.size()])
	book.toggle_filter("types", "character")
	expect.call("只看装备", func(c): return c.type == "equipment")
	book.toggle_filter("types", "character")
	book.toggle_filter("stars", 2)
	expect.call("2★", func(c): return c.star == 2)
	book.toggle_filter("stars", 1)
	expect.call("1★ 或 2★", func(c): return c.star in [1, 2])
	book.toggle_filter("races", "elf")
	expect.call("1★ 或 2★，且是精灵", func(c): return c.star in [1, 2] and "elf" in c.get("races", []))
	book.reset_filters()
	book.toggle_filter("special", "shelter")
	expect.call("庇护", func(c): return c.get("special_skills") is Dictionary and c.special_skills.has("shelter"))
	book.reset_filters()
	book.set_search("集结")
	if book.shown.is_empty():
		_failures.append("[smoke-book] 搜索“集结”应有结果")
	book.reset_filters()
	book.set_sort("strength")
	var strengths: Array = book.shown.map(func(id): return CardDB.card(id).get("strength", 0))
	if strengths[0] != strengths.max():
		_failures.append("[smoke-book] 按战斗力排序，第一张应是最高的")
	var detail: CardDetail = book.open_detail("porcupine")
	if book.find_children("*", "CardDetail", true, false).size() != 1:
		_failures.append("[smoke-book] 点卡应该打开细看面板")
	detail.close()
	# "觉醒"勾选块：角色显示觉醒版，搜索、排序按觉醒后的；装备不变；点开是觉醒版；关掉换回来
	book.set_search("两次")
	var before: Array = book.shown.duplicate()
	book.awakened_toggle.button_pressed = true
	if not book.awakened or "forest_archer" in before or "forest_archer" not in book.shown:
		_failures.append("[smoke-book] 切到觉醒后应按觉醒后的文字搜索（“两次”找得到密林射手），实际 %s → %s" % [before, book.shown])
	book.reset_filters()
	if book._cells["soldier"].get_child(0)._character.get("id") != "soldier_awakened" or book._cells["iron_sword"].get_child(0)._equipment.get("id") != "iron_sword":
		_failures.append("[smoke-book] 切到觉醒后角色应显示觉醒版，装备不变")
	book.set_sort("strength")
	strengths = book.shown.map(func(id): return CardDB.card(CardDB.form(id, true)).get("strength", 0))
	if strengths[0] != strengths.max() or strengths.max() == CardDB.all().values().map(func(c): return c.get("strength", 0)).max():
		_failures.append("[smoke-book] 切到觉醒后应按觉醒后的战斗力排序")
	book.set_sort("no")
	detail = book.open_detail("soldier")
	if detail.card_id != "soldier_awakened" or not detail.awakened_form:
		_failures.append("[smoke-book] 切到觉醒后点开应是觉醒版，实际 %s" % detail.card_id)
	detail.close()
	book.awakened_toggle.button_pressed = false
	if book._cells["soldier"].get_child(0)._character.get("id") != "soldier":
		_failures.append("[smoke-book] 关掉觉醒应换回原版")


## 布阵交互规则（docs/design/game-design.md 第 7 节），用第一关的手牌：
## 秃鹫、食人花、半精灵人、虎人、战旗、尖刺拳套
func _check_lineup_rules(manager: Node) -> void:
	var setup: Node = manager.current_scene
	var s: Array = setup.get_node("player_card_slots").get_children()
	setup._on_start_battle_pressed()
	await _frames(1)
	if manager.has_node("main"):
		_failures.append("[smoke-lineup] 一个角色都没上场也开始了战斗")
	for dialog in setup.find_children("*", "Dialog", true, false):
		dialog._close(true)
	await _frames(1)
	# 拖动：移动超过点一下的距离才打开拖动层；能放的卡位写着动作名；右键、Esc 取消，放回手牌
	var cards: Node = setup.get_node("advanced_card_manager")
	var dragged := _hand_card(setup, "vulture")
	cards.start_drag(dragged)
	if cards.layer != null:
		_failures.append("[smoke-drag] 还没移动就打开了拖动层")
	cards.drag_to(s[0].global_position)
	var deploy_all := {"hand": "ui.drop.hand"}
	for i in s.size():
		deploy_all[i] = "ui.drop.deploy"
	_expect_zones(cards, s, deploy_all, "闯关：拖手牌的角色，队列空着")
	if cards.layer.hot.get("target") != s[0] or dragged.modulate.a >= 1:
		_failures.append("[smoke-drag] 指针所在的卡位应发光，原卡留下半透明的影子")
	cards.cancel_drag()
	await _frames(1)
	if cards.layer != null or dragged not in setup.get_node("player_hand").player_hand or dragged.modulate != Color.WHITE:
		_failures.append("[smoke-drag] 取消拖动后应关掉拖动层，卡回到手牌")
	cards.start_drag(dragged)
	cards.drag_to(s[2].global_position)
	manager.back()
	await _frames(1)
	if cards.card_being_dragged != null or dragged not in setup.get_node("player_hand").player_hand or Modal.top(self) != null:
		_failures.append("[smoke-drag] 拖动中 Esc 应先取消拖动，不打开菜单")
	cards.start_drag(_hand_card(setup, "war_banner"))
	cards.drag_to(s[0].global_position)
	_expect_zones(cards, s, {"hand": "ui.drop.hand"}, "闯关：拖装备，队列空着（空卡位不亮）")
	cards.cancel_drag()
	var steps := [
		["war_banner", 0, [[]], "装备不能单独上场"],
		["vulture", 0, [["vulture", ""]], "角色放入空格"],
		["maneater", 1, [["vulture", ""], ["maneater", ""]], "角色放入空格"],
		["war_banner", 0, [["vulture", "war_banner"], ["maneater", ""]], "装备拖到角色上：合并"],
		["spiked_gauntlet", 0, [["vulture", "spiked_gauntlet"], ["maneater", ""]], "装备拖到已合并的卡上：换装备"],
		[1, 0, [["maneater", ""], ["vulture", "spiked_gauntlet"]], "场上互换"],
		["half_elf", 0, [["half_elf", ""], ["vulture", "spiked_gauntlet"]], "手牌占位"],
		[1, -1, [["half_elf", ""], []], "拖到格子以外：拆开回手"],
		[0, 0, [["half_elf", ""], []], "拖回原来的格子：不变"],
	]
	for step in steps:
		var card = s[step[0]].card_in_slot if step[0] is int else _hand_card(setup, step[0])
		_drag(setup, card, s[step[1]] if step[1] >= 0 else null)
		await _frames(1)
		var got := []
		for i in step[2].size():
			var c = s[i].card_in_slot
			got.append([c.card_id, c.equip_id] if c else [])
		if got != step[2]:
			_failures.append("[smoke-lineup] %s：期望 %s，实际 %s" % [step[3], step[2], got])
	for id in ["war_banner", "maneater", "vulture", "spiked_gauntlet"]:
		if _hand_card(setup, id) == null:
			_failures.append("[smoke-lineup] %s 应该回到手牌" % id)
	# 区域和动作名：第 1 位半精灵人。手牌的角色：有人"替换"、空的"上场"；装备：只有有人的"装备"；场上的卡：别的卡位"移到这里"、"互换"，原来的卡位不亮
	var labels := {"hand": "ui.drop.hand", 0: "ui.drop.replace"}
	for i in range(1, s.size()):
		labels[i] = "ui.drop.deploy"
	cards.start_drag(_hand_card(setup, "maneater"))
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, labels, "闯关：拖手牌的角色")
	cards.cancel_drag()
	cards.start_drag(_hand_card(setup, "spiked_gauntlet"))
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, {"hand": "ui.drop.hand", 0: "ui.drop.equip"}, "闯关：拖手牌的装备")
	cards.cancel_drag()
	_drag(setup, _hand_card(setup, "maneater"), s[3])
	labels = {"hand": "ui.drop.hand", 3: "ui.drop.swap"}
	for i in range(1, s.size()):
		if i != 3:
			labels[i] = "ui.drop.move"
	cards.start_drag(s[0].card_in_slot)
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, labels, "闯关：拖场上的卡")
	cards.drag_to(cards.player_hand_reference.row_rect().get_center())
	cards.finish_drag()
	await _frames(1)
	if s[0].card_in_slot != null or _hand_card(setup, "half_elf") == null:
		_failures.append("[smoke-lineup] 场上的卡拖到手牌那一排应回手")
	_drag(setup, s[3].card_in_slot, null)
	_drag(setup, _hand_card(setup, "half_elf"), s[0])
	# 整理手牌：按图鉴的默认顺序（卡牌序号）
	var hand: Node = setup.get_node("player_hand")
	hand.sort_hand()
	var numbers: Array = hand.player_hand.map(func(c): return CardDB.card(c.card_id if c.card_id else c.equip_id).no)
	var sorted := numbers.duplicate()
	sorted.sort()
	if numbers != sorted:
		_failures.append("[smoke-lineup] 整理手牌后应按序号排列，实际 %s" % [numbers])


## 齿轮菜单和 Esc：齿轮在右上角；Esc 先关面板，再开菜单、关菜单；菜单 → 设置盖在上面，Esc 关掉设置回到菜单，阵容还在
func _check_menu(manager: Node, page: Control) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-menu] " + text)
	var menus := func() -> Array: return page.find_children("*", "GameMenu", true, false).filter(func(m): return not m.is_queued_for_deletion())
	var gear: Button = page.get_node("Gear")
	if gear.get_global_rect().end.x < page.size.x - 40 or gear.get_global_rect().position.y > 40:
		fail.call("齿轮应在右上角，实际 %s" % gear.get_global_rect())
	# 手机上只有图标的按钮点击范围是 110（图形 66 不变），PC 上就是图形
	var touch := global_var.touch
	for on in [true, false]:
		global_var.touch = on
		var probe := HitButton.make(GameMenu.GEAR, 66)
		probe.size = Vector2(66, 66)
		if probe._has_point(Vector2(-20, 33)) != on or probe._has_point(Vector2(-30, 33)):
			fail.call("%s 上图标按钮的点击范围不对" % ("手机" if on else "PC"))
		probe.free()
	global_var.touch = touch
	var lineups: Dictionary = page.lineups.duplicate(true)
	CardDetail.open(page, "soldier", "")
	manager.back()
	await _frames(1)
	if not page.find_children("*", "CardDetail", true, false).is_empty() or not menus.call().is_empty():
		fail.call("有面板时 Esc 应只关面板")
	manager.back()
	if menus.call().size() != 1:
		fail.call("没有面板时 Esc 应打开菜单")
		return
	var menu: GameMenu = menus.call()[0]
	var items: Array = menu.find_children("*", "UiButton", true, false).map(func(b): return b.text)
	if items != ["ui.game_menu.continue", "ui.board.compact", "ui.menu.settings", "ui.common.back"]:
		fail.call("有队列的页面，菜单项应是 继续、紧凑模式、设置、返回，实际 %s" % [items])
	menu.find_child("Settings", true, false).pressed.emit()
	var layers := page.find_children("SettingsLayer", "", true, false)
	if layers.size() != 1 or menu.visible:
		fail.call("菜单里的设置应盖在当前页面上面打开，菜单藏起来")
	else:
		var settings: SettingsScene = layers[0].get_child(0)
		if settings.get_node("Background").visible or manager.current_scene != page:
			fail.call("盖着的设置不应换场景、不应有自己的背景")
		var speed := GameSettings.speed
		settings.set_speed(2.0)
		settings.set_speed(speed)
		manager.back()
		await _frames(1)
		if is_instance_valid(layers[0]) or menus.call().size() != 1 or not menu.visible:
			fail.call("Esc 应先关掉设置、回到菜单")
	manager.back()
	await _frames(1)
	if not menus.call().is_empty():
		fail.call("再按 Esc 应关掉菜单")
	if page.lineups != lineups:
		fail.call("开关菜单和设置后阵容应不变")
	gear.pressed.emit()
	menu = menus.call()[0] if menus.call().size() == 1 else null
	if menu == null:
		fail.call("点齿轮应打开菜单")
		return
	menu.find_child("Continue", true, false).pressed.emit()
	await _frames(1)
	if not menus.call().is_empty():
		fail.call("“继续”应关掉菜单")


## 战斗中打开菜单：回放照常推进（不暂停）；菜单里"返回"中途回到开战前的页面，不报错
func _check_battle_menu(manager: Node, page: Control) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-battle-menu] " + text)
	page._on_start_battle_pressed()
	await _frames(2)
	var battle: Control = manager.get_node("main")
	var battle_manager: Node = battle.get_node("battle_manager")
	battle_manager.battle_speed = 2.0
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	var menu: GameMenu = battle.open_menu()
	var shown := func() -> Array: return [battle.get_node("%PhaseLabel").text, battle.get_node("%Sub").text, battle_manager.winner]
	var before: Array = shown.call()
	await create_timer(1.5).timeout
	if paused or shown.call() == before:
		fail.call("菜单打开时战斗应照常推进，实际停在 %s" % [before])
	var layer := menu.open_settings()
	await create_timer(0.3).timeout
	layer.close()
	await _frames(1)
	if battle_manager.winner != 0:
		fail.call("测试要在战斗中途返回，战斗已经结束了（调慢速度）")
	menu.find_child("Back", true, false).pressed.emit()
	await _frames(3)
	if manager.has_node("main") or not page.visible or manager.current_scene != page:
		fail.call("菜单里的“返回”应回到开战前的页面")


## 细看面板：带装备的角色有"组成"，点小卡看单张、返回；按钮先关面板再执行；点框外、叉、Esc 关闭；打开时快看消失
func _check_detail(page: Control) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-detail] " + text)
	var release := func(target: Control) -> void:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		target.gui_input.emit(click)
	var pressed := []
	var detail := CardDetail.open(page, "tiger_man", "war_banner", {"actions": [CardDetail.Action.new("ui.sandbox.remove", func(): pressed.append(1))]})
	await _frames(1)
	var part: Control = detail.find_child("Part_war_banner", true, false)
	if part == null or detail.find_child("Part_tiger_man", true, false) == null:
		fail.call("带装备的角色应有组成：角色、装备两张小卡")
		detail.close()
		return
	release.call(part)
	if detail.single != "war_banner" or detail._big._character or detail._big._equipment.get("id") != "war_banner":
		fail.call("点装备的小卡应看单张装备，实际 %s" % detail.single)
	if not detail.find_children("*", "UiButton", true, false).is_empty():
		fail.call("看单张时不应有动作按钮")
	detail.show_single("")
	await _frames(1)
	if detail._big._character.get("id") != "tiger_man" or detail._big._equipment.get("id") != "war_banner":
		fail.call("返回后应看合起来的那张")
	var buttons := detail.find_children("*", "UiButton", true, false)
	if buttons.size() != 1:
		fail.call("应有 1 个动作按钮，实际 %d 个" % buttons.size())
	else:
		buttons[0].pressed.emit()
		await _frames(1)
		if pressed != [1] or is_instance_valid(detail):
			fail.call("点动作按钮应先关面板再执行")
	# 点框外、右上角的叉关闭；单张没有组成
	detail = CardDetail.open(page, "soldier", "")
	if detail.find_child("Part_soldier", true, false) != null:
		fail.call("单张不应有组成")
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	detail._gui_input(outside)
	await _frames(1)
	if is_instance_valid(detail):
		fail.call("点框外应关掉面板")
	detail = CardDetail.open(page, "", "iron_sword")
	var peek: CardPeek = page.find_children("*", "CardPeek", true, false)[0]
	peek.show_card("soldier", "", Rect2(800, 500, 250, 350))
	if peek.visible:
		fail.call("面板开着时不应出现快看")
	var close: Button = detail.find_children("*", "Button", true, false).filter(func(b): return b.icon == Dialog.CLOSE_ICON)[0]
	close.pressed.emit()
	await _frames(1)
	if is_instance_valid(detail):
		fail.call("点右上角的叉应关掉面板")
	# 有觉醒版的角色：大卡上方"原版 / 觉醒后"，打开时是这张牌本来的形态；切到觉醒后多"觉醒：变了什么"，点大卡也切，只是预览；
	# 看单张的装备、单独的装备没有切换；觉醒牌打开时是觉醒后
	detail = CardDetail.open(page, "soldier", "iron_sword")
	await _frames(1)
	if not detail.above_card.visible or detail.awakened_form or detail.change.visible:
		fail.call("有觉醒版的角色应有切换，打开时是原版、没有变了什么")
	detail._forms[true].pressed.emit()
	var lines: Array = detail.change.get_child(1).get_children().map(func(l): return l.text) if detail.change.get_child_count() > 1 else []
	if detail._big._character.get("id") != "soldier_awakened" or detail.card_id != "soldier" or not detail.change.visible \
			or lines != load_card.awakening_changes("soldier"):
		fail.call("切到觉醒后大卡应是觉醒版、列出变了什么（%s），打开的牌不变；实际 %s、%s" % [load_card.awakening_changes("soldier"), detail._big._character.get("id"), lines])
	release.call(detail._big.get_parent())
	if detail.awakened_form or detail._big._character.get("id") != "soldier" or detail._forms[true].button_pressed:
		fail.call("点大卡应切回原版")
	detail.show_single("iron_sword")
	if detail.above_card.visible:
		fail.call("看单张的装备时不应有切换")
	detail.close()
	detail = CardDetail.open(page, "", "iron_sword")
	if detail.above_card.visible:
		fail.call("装备不应有切换")
	detail.close()
	detail = CardDetail.open(page, "soldier_awakened", "")
	await _frames(1)
	if not detail.awakened_form or not detail.change.visible or not detail._forms[true].button_pressed:
		fail.call("觉醒牌打开时应是觉醒后")
	detail.close()
	# 未知的牌：未知的角色、单独的未知装备打不开，也没有快看；角色已知、装备未知的照常打开，组成里的装备点不开
	var U := CardFace.UNKNOWN
	if CardDetail.open(page, U, "") != null or CardDetail.open(page, U, U) != null or CardDetail.open(page, "", U) != null:
		fail.call("未知的牌不应打开面板")
	peek.show_card(U, "", Rect2(800, 500, 250, 350))
	if peek.visible:
		fail.call("未知的牌不应有快看")
	peek.show_card("soldier", U, Rect2(800, 500, 250, 350))
	if not peek.visible:
		fail.call("角色已知、装备未知的应有快看")
	peek.hide_card()
	detail = CardDetail.open(page, "soldier", U)
	part = detail.find_child("Part_unknown", true, false) if detail else null
	if part == null:
		fail.call("角色已知、装备未知时应打开面板，组成里有问号")
	else:
		release.call(part)
		if detail.single != "":
			fail.call("组成里未知的装备不应能看单张")
		if detail._gloss.get_child_count() != CardDetail.card_terms(CardDB.card("soldier")).size():
			fail.call("装备未知时说明应只有角色的")
		detail.close()


## 快看：长按到时间才出现，松开时报告是长按（不算点一下）；短按不出现；PC 悬停停一会儿才出现，移开消失
func _check_peek(peek: CardPeek) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-peek] " + text)
	var anchor := Rect2(800, 500, 250, 350)
	peek.press_on("soldier", "", anchor)
	await create_timer(CardPeek.LONG_PRESS / 2).timeout
	if peek.visible or peek.press_off():
		fail.call("按住不到 %s 秒就松开：不应出现、不算长按" % CardPeek.LONG_PRESS)
	peek.press_on("soldier", "iron_sword", anchor)
	await create_timer(CardPeek.LONG_PRESS + 0.1).timeout
	if not peek.visible:
		fail.call("长按 %s 秒后应出现" % CardPeek.LONG_PRESS)
	if not peek.press_off() or peek.visible:
		fail.call("长按后松开应消失，并报告是长按")
	var touch := global_var.touch
	global_var.touch = false
	peek.hover_on("soldier", "", anchor)
	if peek.visible:
		fail.call("悬停应等 %s 秒再出现" % CardPeek.HOVER_DELAY)
	await create_timer(CardPeek.HOVER_DELAY + 0.1).timeout
	if not peek.visible:
		fail.call("悬停 %s 秒后应出现" % CardPeek.HOVER_DELAY)
	peek.hover_off()
	if peek.visible:
		fail.call("移开应消失")
	# PC 上按住 Shift：临时显示另一种形态（原版的显示觉醒后，觉醒的显示原版），松开换回来
	var shift := func(pressed: bool) -> void:
		var key := InputEventKey.new()
		key.keycode = KEY_SHIFT
		key.pressed = pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()
	for id in ["soldier", "soldier_awakened"]:
		peek.show_card(id, "", anchor)
		shift.call(true)
		var held: String = peek._face._character.get("id", "")
		shift.call(false)
		if held != CardDB.form(id, not CardDB.is_awakened(id)) or peek._face._character.get("id") != id:
			fail.call("%s：按住 Shift 应显示另一种形态、松开换回来，实际 %s、%s" % [id, held, peek._face._character.get("id")])
	peek.hide_card()
	global_var.touch = true
	peek.hover_on("soldier", "", anchor)
	await create_timer(CardPeek.HOVER_DELAY + 0.1).timeout
	if peek.visible:
		fail.call("手机上悬停（触摸模拟的鼠标经过）不应出现")
	global_var.touch = touch


## 闯关布阵的细看面板（接着 _check_lineup_rules：第 1 位半精灵人，其余空着）：
## 手牌的角色"上场"到第一个空卡位，带装备的多一个"拆开"；场上的卡"回手牌"；对方的卡没有按钮；没有空位时"上场"灰掉
func _check_setup_detail(setup: Node) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-setup-detail] " + text)
	var cards: Node = setup.get_node("advanced_card_manager")
	var s: Array = setup.get_node("player_card_slots").get_children()
	# 点一下：按下又松开、没动
	var tap := func(card: Node) -> CardDetail:
		if cards.can_pick(card):
			cards.start_drag(card)
			cards.finish_drag()
		else:
			cards.tap_card(card)
		var open := setup.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
		return open[0] if open.size() == 1 else null
	var buttons := func(detail: CardDetail) -> Dictionary:
		var found := {}
		for button in detail.find_children("*", "UiButton", true, false):
			found[button.text] = button
		return found
	var detail: CardDetail = tap.call(_hand_card(setup, "vulture"))
	if detail == null:
		fail.call("点手牌应打开细看面板")
		return
	var found: Dictionary = buttons.call(detail)
	if found.keys() != ["ui.level_setup.deploy"] or found["ui.level_setup.deploy"].disabled:
		fail.call("手牌的角色应只有可以按的“上场”，实际 %s" % [found.keys()])
		detail.close()
		return
	found["ui.level_setup.deploy"].pressed.emit()
	await _frames(1)
	if s[1].card_in_slot == null or s[1].card_in_slot.card_id != "vulture":
		fail.call("“上场”应放到第一个空卡位（第 2 位）")
		return
	detail = tap.call(s[1].card_in_slot)
	found = buttons.call(detail)
	if found.keys() != ["ui.level_setup.to_hand"]:
		fail.call("场上的卡应只有“回手牌”，实际 %s" % [found.keys()])
	else:
		found["ui.level_setup.to_hand"].pressed.emit()
		await _frames(1)
		if s[1].card_in_slot != null or _hand_card(setup, "vulture") == null:
			fail.call("“回手牌”后第 2 位应空着、秃鹫回到手牌")
	# 带装备的手牌：半精灵人装上战旗，再被秃鹫占位，整张回手
	_drag(setup, _hand_card(setup, "war_banner"), s[0])
	_drag(setup, _hand_card(setup, "vulture"), s[0])
	await _frames(1)
	var combined: Node = null
	for card in setup.get_node("player_hand").player_hand:
		if card.card_id == "half_elf" and card.equip_id == "war_banner":
			combined = card
	if combined == null:
		fail.call("被占位的带装备的卡应整张回手")
		return
	if combined.behind == null or combined.behind.position != Vector2(combined.BEHIND, -combined.BEHIND):
		fail.call("手牌里带装备的角色后面应叠着装备牌、往右上错开")
	detail = tap.call(combined)
	found = buttons.call(detail)
	if found.keys() != ["ui.level_setup.deploy", "ui.level_setup.split"]:
		fail.call("带装备的手牌应有“上场”“拆开”，实际 %s" % [found.keys()])
		detail.close()
	else:
		found["ui.level_setup.split"].pressed.emit()
		await _frames(1)
		if _hand_card(setup, "half_elf") == null or _hand_card(setup, "war_banner") == null:
			fail.call("“拆开”后手牌里应有半精灵人和战旗两张")
	# 对方的卡：没有按钮，不会进手牌
	var enemy: Node = cards.enemy_cards[0]
	detail = tap.call(enemy)
	if detail == null or not buttons.call(detail).is_empty() or enemy in setup.get_node("player_hand").player_hand:
		fail.call("对方的卡应打开没有按钮的面板，也不进手牌")
	if detail:
		detail.close()
	# 双击：手牌的角色上场到第一个空卡位（第 2 位）；装备、场上的卡双击没有作用（面板开着）；第二下来得太晚不算
	detail = tap.call(_hand_card(setup, "maneater"))
	_second_tap(detail)
	await _frames(1)
	if s[1].card_in_slot == null or s[1].card_in_slot.card_id != "maneater" or is_instance_valid(detail) and not detail.is_queued_for_deletion():
		fail.call("双击手牌的角色应关掉面板、上场到第 2 位")
	for card in [_hand_card(setup, "war_banner"), s[1].card_in_slot]:
		detail = tap.call(card)
		_second_tap(detail)
		if detail.is_queued_for_deletion() or s[1].card_in_slot.card_id != "maneater":
			fail.call("双击装备、场上的卡应没有作用")
		detail.close()
		await _frames(1)
	detail = tap.call(_hand_card(setup, "half_elf"))
	detail._double_until = Time.get_ticks_msec() - 1
	_second_tap(detail)
	if detail.is_queued_for_deletion() or s[2].card_in_slot != null:
		fail.call("第二下超过 %s 秒不算双击" % CardDetail.DOUBLE_TAP)
	detail.close()
	await _frames(1)
	# 没有空位：卡位都占满（这一关 7 个卡位，手牌的角色不够，先多发几张），"上场"灰掉
	for id in ["toad", "fairy", "wisp", "soldier"]:
		cards.add_card_to_hand_by_id(id)
	for slot in s:
		if slot.card_in_slot == null:
			var spare: Array = setup.get_node("player_hand").player_hand.filter(func(c): return c.card_id != "" and c.equip_id == "")
			if spare.is_empty():
				break
			cards.place_card(spare[0], slot)
	var left: Array = setup.get_node("player_hand").player_hand.filter(func(c): return c.card_id != "")
	if s.all(func(slot): return slot.card_in_slot != null) and not left.is_empty():
		detail = tap.call(left[0])
		if not buttons.call(detail)["ui.level_setup.deploy"].disabled:
			fail.call("没有空位时“上场”应灰掉")
		_second_tap(detail)
		if not left[0].has_meta("shake") or left[0] not in setup.get_node("player_hand").player_hand:
			fail.call("没有空位时双击，牌应抖一下、留在手牌")
	else:
		fail.call("没能把卡位占满")
	await _frames(1)


## 手牌的排法：8 张、12 张。都在这一排里、贴着底、不超过牌少时的大小；8 张只整排缩小（不小于 0.8 倍）；
## 12 张叠压：不小于 0.68 倍，每张露出的不少于七成、也不少于卡名的右端。场上的卡没有叠在后面的装备牌
func _check_hand(setup: Node) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-hand] " + text)
	var hand: Node = setup.get_node("player_hand")
	var cards: Node = setup.get_node("advanced_card_manager")
	var extra := ["toad", "fairy", "wisp", "soldier", "paladin", "porcupine", "holy_water", "necklace", "iron_sword", "holy_shield", "tiger", "angel"]
	for count in [8, 12]:
		while hand.player_hand.size() > count:
			var card = hand.player_hand.back()
			hand.remove_card_from_hand(card)
			card.free()
		while hand.player_hand.size() < count:
			cards.add_card_to_hand_by_id(extra.pop_front())
		var plan: Dictionary = hand.arrangement()
		var s0: float = hand.card_scale
		var width: float = CardFace.WIDTH * plan.scale
		var row: Rect2 = hand.row_rect().grow_individual(0, -12, 0, -12)
		for card in hand.player_hand:
			var rect := Rect2(card.starting_position - card.face.get_size() / 2, card.face.get_size())
			if rect.position.x < row.position.x - 0.5 or rect.end.x > row.end.x + 0.5 or absf(rect.end.y - row.end.y) > 0.5:
				fail.call("%d 张：牌应在这一排里、贴着底，实际 %s，这一排 %s" % [count, rect, row])
				break
		if plan.scale > s0 + 0.001:
			fail.call("%d 张：不应比牌少时大" % count)
		if count == 8 and plan.scale < 0.8 * s0 - 0.001:
			fail.call("8 张应只整排缩小（不小于 0.8 倍），实际 %.2f 倍" % (plan.scale / s0))
		if count == 12:
			var longest: float = hand.player_hand.map(func(c): return CardFace.name_width(c.card_id if c.card_id else c.equip_id)).max()
			var need: float = maxf(0.7 * width, (CardFace.WIDTH / 2 + longest / 2) * plan.scale)
			if plan.scale < 0.68 * s0 - 0.001 or plan.step < need - 0.5:
				fail.call("12 张：不小于 0.68 倍、每张露出 %d 以上，实际 %.2f 倍、露出 %d" % [need, plan.scale / s0, plan.step])
	if cards.get_parent().get_node("player_card_slots").get_children().any(func(slot): return slot.card_in_slot and slot.card_in_slot.behind):
		fail.call("场上的卡不应叠着装备牌")


## 悬停一律是指针下最上面那张（12 张叠压的手牌）：两张重叠的地方是上面那张，只露出下面那张的地方是下面那张，移开是没有
func _check_hover(setup: Node) -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-hover] " + text)
	var board: BoardDrag = setup.get_node("advanced_card_manager")
	var cards: Array = setup.get_node("player_hand").player_hand
	for card in cards:
		card.stop_moving()
		card.position = card.starting_position
	await physics_frame
	var lower = cards[4]
	var upper = cards[5]
	var half: Vector2 = upper.face.get_size() / 2
	var at := {"重叠的地方": [Vector2(upper.position.x - half.x + 4, upper.position.y), upper],
		"只露出下面那张的地方": [Vector2(lower.position.x - half.x + 4, lower.position.y), lower], "牌外": [Vector2(4, 4), null]}
	for where in at:
		# 无头运行时窗口和画布的大小不同：按屏幕变换换算成 Input 的坐标
		var motion := InputEventMouseMotion.new()
		motion.position = board.get_viewport().get_screen_transform() * board.get_canvas_transform() * at[where][0]
		motion.global_position = motion.position
		Input.parse_input_event(motion)
		await physics_frame
		board._update_hover()
		if board.hovered != at[where][1]:
			fail.call("指针在%s应悬停 %s，实际 %s（指针 %s）" % [where, at[where][1].card_id if at[where][1] else "没有",
				board.hovered.card_id if board.hovered else "没有", board.get_global_mouse_position()])


## 手机上的安全区和点击范围（按样稿的数模拟安全区，页面画在 2376 × 1080 的视口里）：科研模式、闯关布阵的齿轮、按钮、卡位、手牌、选卡区都在安全区里面；
## 右列按钮、选卡区顶栏的点击范围不小于 110、相邻的不重叠，勾选块排在顶栏里（屏幕窄时收进"筛选"按钮和面板，觉醒、我方 / 对方留在顶栏）；
## 右列不压住齿轮和选卡区（安全区上下多留一些也是）
func _check_safe_area() -> void:
	var fail := func(text: String) -> void: _failures.append("[smoke-safe] " + text)
	var touch := global_var.touch
	global_var.touch = true
	SafeArea.simulated = SafeArea.MOCKUP
	var view := SubViewport.new()
	view.size = Vector2i(2376, 1080)
	root.add_child(view)
	var hit := func(control: Control) -> Rect2:
		var r := Rect2(-control.hit_pad, control.size + control.hit_pad * 2) if control is HitButton else HitButton.hit_rect(control, true)
		return Rect2(control.global_position + r.position, r.size)
	var inside := func(label: String, rect: Rect2, safe: Rect2) -> void:
		if not safe.grow(0.5).encloses(rect):
			fail.call("%s 应在安全区里面，实际 %s，安全区 %s" % [label, rect, safe])
	# 一组按钮：点击范围都不小于 110，两两不重叠
	var check_hits := func(label: String, controls: Array) -> void:
		var rects := controls.map(hit)
		for i in rects.size():
			if rects[i].size.x < HitButton.HIT - 0.5 or rects[i].size.y < HitButton.HIT - 0.5:
				fail.call("%s 第 %d 个的点击范围 %s 小于 110" % [label, i + 1, rects[i].size])
			for j in range(i + 1, rects.size()):
				if rects[i].intersection(rects[j]).has_area():
					fail.call("%s 第 %d、%d 个的点击范围重叠" % [label, i + 1, j + 1])

	var sandbox: Control = load("res://scenes/sandbox/sandbox.tscn").instantiate()
	view.add_child(sandbox)
	await _frames(2)
	var safe := SafeArea.rect(view)
	var picker: CardPicker = sandbox.get_node("Picker")
	inside.call("科研模式的齿轮", hit.call(sandbox.get_node("Gear")), safe)
	# 右列：手机上交换双方、清空全部并排；点击范围不伸进选卡区，也不压住齿轮。安全区上下再多留一些（真机的状态栏、手势条）也要放得下
	for margins in [SafeArea.MOCKUP, {"left": 132.0, "top": 0.0, "right": 132.0, "bottom": 110.0}]:
		SafeArea.simulated = margins
		sandbox._layout()
		await _frames(1)
		var room := SafeArea.rect(view)
		var buttons: Array = sandbox.get_node("RightColumn").find_children("*", "UiButton", true, false)
		check_hits.call("科研模式的右列", buttons)
		var lowest := 0.0
		for button in buttons:
			inside.call("科研模式的 " + button.name, hit.call(button), room)
			lowest = maxf(lowest, hit.call(button).end.y)
		var column: Rect2 = sandbox.get_node("RightColumn").get_global_rect()
		if column.position.y < sandbox.get_node("Gear").get_global_rect().end.y or lowest > picker.position.y:
			fail.call("科研模式的右列应在齿轮下面、点击范围在选卡区上面，实际 %s，最下面的点击范围到 %d，选卡区从 %d 开始" % [column, lowest, picker.position.y])
		inside.call("选卡区", picker.get_global_rect(), room)
		for slot in sandbox._slots[1] + sandbox._slots[2]:
			inside.call("科研模式的卡位", Rect2(slot.global_position - slot.size / 2, slot.size), room)
	# 选卡区的顶栏：标签页、星级和种族的勾选块、搜索框、觉醒、我方 / 对方的切换排在一行放得下（不左右拖动，没有"筛选"按钮），
	# 点击范围都在顶栏里、不小于 110、不重叠；搜索框不窄于 PHONE_SEARCH_MIN
	SafeArea.simulated = SafeArea.MOCKUP
	sandbox._layout()
	await _frames(1)
	var search_box: LineEdit = picker.find_children("*", "LineEdit", true, false)[0]
	var tabs := picker.find_children("*", "TabButton", true, false)
	if not picker.inline_filters or picker.filter_button.is_visible_in_tree() or search_box.size.x < CardPicker.PHONE_SEARCH_MIN - 0.5:
		fail.call("手机宽度下勾选块应排在顶栏里，搜索框至少 %d 宽，实际 %d" % [CardPicker.PHONE_SEARCH_MIN, search_box.size.x])
	var head: Array = tabs + picker._stars.values() + picker._races.values() + [search_box, picker.awakened_toggle, picker.side_toggle]
	check_hits.call("选卡区的顶栏", head)
	var cards_top: float = picker._scroll.get_global_rect().position.y
	for control in head:
		var r: Rect2 = hit.call(control)
		inside.call("选卡区顶栏的 " + control.get_class(), r, safe)
		if r.position.y < picker.position.y or r.end.y > cards_top + 0.5 or r.end.x > picker.get_global_rect().end.x:
			fail.call("选卡区顶栏的点击范围应在顶栏里，实际 %s" % r)
			break
	# 屏幕窄（这里把安全区左右放宽到 330）：勾选块收进"筛选"按钮，点开是筛选面板（盖在页面上的一层）；
	# 勾选块点击范围不小于 110、不重叠；点了立刻生效，筛选按钮变金框；关掉后勾选块放回去；屏幕宽回来又排回顶栏
	SafeArea.simulated = {"left": 330.0, "top": 0.0, "right": 330.0, "bottom": 50.0}
	sandbox._layout()
	await _frames(1)
	if picker.inline_filters or not picker.filter_button.is_visible_in_tree():
		fail.call("顶栏放不下时勾选块应收进“筛选”按钮")
	check_hits.call("选卡区的顶栏（收起勾选块）", tabs + [picker.filter_button, search_box, picker.awakened_toggle, picker.side_toggle])
	var panel: Modal = picker.open_filters()
	await _frames(2)
	if Modal.top(self) != panel:
		fail.call("筛选面板应是盖在页面上的一层")
	var chips: Array = picker._stars.values() + picker._races.values()
	check_hits.call("筛选面板的勾选块", chips)
	for chip in chips:
		inside.call("筛选面板的勾选块", hit.call(chip), safe)
	picker._races["beast"].pressed.emit()
	if picker.races != ["beast"] or not picker.filter_button.button_pressed:
		fail.call("筛选面板里点种族应立刻生效，筛选按钮变金框")
	panel.close()
	await _frames(1)
	if picker._star_row.get_parent() != picker._filter_home or picker._race_row.get_parent() != picker._filter_home:
		fail.call("关掉筛选面板后勾选块应放回选卡区")
	picker._toggle_race("beast")
	if picker.filter_button.button_pressed:
		fail.call("没有筛选条件时筛选按钮不应是金框")
	SafeArea.simulated = SafeArea.MOCKUP
	sandbox._layout()
	await _frames(1)
	if not picker.inline_filters or picker._star_row.get_parent() == picker._filter_home:
		fail.call("屏幕宽回来，勾选块应排回顶栏")
	sandbox.free()

	var setup: Control = load("res://scenes/level/level_setup.tscn").instantiate()
	setup.level_id = LevelDB.all().keys()[0]
	view.add_child(setup)
	await _frames(2)
	inside.call("闯关布阵的齿轮", hit.call(setup.get_node("Gear")), safe)
	var buttons: Array = setup.get_node("RightColumn").find_children("*", "UiButton", true, false)
	check_hits.call("闯关布阵的右列", buttons)
	for button in buttons:
		inside.call("闯关布阵的 " + button.name, hit.call(button), safe)
	for slot in setup.get_node("player_card_slots").get_children():
		inside.call("闯关布阵的卡位", Rect2(slot.global_position - slot.size / 2, slot.size), safe)
	inside.call("手牌那一排", setup.get_node("player_hand").row_rect().grow_individual(0, -12, 0, -12), safe)
	setup.free()

	# 冒险模式的备战页面：齿轮、经济区的按钮、战斗区的按钮点击范围不小于 110、不重叠，都在安全区里面；
	# 商店的牌、卡位、手牌那一排、卖出的判定范围、左下角的牌子也在里面（卖出的底色铺到屏幕边）
	# （开发模式开着：齿轮、收起下面的"调试"也算进去）
	AdventureRun.start(3, "easy", false)
	var dev_mode := GameSettings.dev_mode
	GameSettings.dev_mode = true
	var build: Control = load("res://scenes/adventure/build.tscn").instantiate()
	view.add_child(build)
	await _frames(2)
	var econ: EconPanel = build.econ
	var econ_buttons: Array = [build.get_node("Gear"), build.fold_button, build.debug_button, econ.level_block, econ.upgrade, econ.refresh_button,
		econ.lock_button]
	check_hits.call("备战页面的齿轮和经济区", econ_buttons)
	var battle_buttons: Array = build.battle.find_children("*", "HitButton", true, false) + [build.start_button]
	check_hits.call("备战页面的战斗区", battle_buttons)
	for control in econ_buttons + battle_buttons:
		inside.call("备战页面的 " + control.name, hit.call(control), safe)
	for card in build.board.shop_cards:
		var face_size: Vector2 = card.face.get_size()
		inside.call("商店的牌", Rect2(card.global_position - face_size / 2, face_size + Vector2(0, ShopOffer.INFO_GAP + ShopOffer.INFO_H)), safe)
	for slot in build.slots:
		inside.call("备战页面的卡位", Rect2(slot.global_position - slot.size / 2, slot.size), safe)
	inside.call("备战页面的手牌那一排", build.hand.row_rect().grow_individual(0, -12, 0, -12), safe)
	inside.call("卖出的判定范围", build.board.sell_rect, safe)
	inside.call("左下角的牌子", hit.call(build.plaque), safe)
	# 对手那一行（没选、选了两种样子）：点击范围不小于 110 宽、100 高（夹在卡位和图标按钮之间，扩到碰上为止），
	# 在安全区里，不碰战斗区的按钮和卡位
	for picked in [-1, 0]:
		build.run.picked = picked
		build.refresh()
		await _frames(2)
		var row: FoeRow = build.foe_row
		var row_hit := Rect2(row.global_position + row.hit_rect().position, row.hit_rect().size)
		if row_hit.size.x < HitButton.HIT - 0.5 or row_hit.size.y < 100:
			fail.call("对手那一行的点击范围应不小于 110 宽、100 高，实际 %s" % [row_hit.size])
		inside.call("对手那一行", row_hit, safe)
		for control in battle_buttons:
			if row_hit.intersects(hit.call(control)):
				fail.call("对手那一行的点击范围不应碰到 %s" % control.name)
		for slot in build.slots:
			if row_hit.intersects(Rect2(slot.global_position - slot.size / 2, slot.size)):
				fail.call("对手那一行的点击范围不应伸进卡位")
	build.run.picked = -1
	build.refresh()
	if hit.call(build.plaque).intersects(build.hand.row_rect().grow_individual(0, -12, 0, -12)):
		fail.call("左下角的牌子不应压住手牌那一排")
	if not build.board.sell_paint.encloses(build.board.sell_rect) or build.board.sell_paint.end.x < view.size.x - 0.5:
		fail.call("卖出的底色应铺到屏幕边")
	# 收起成细栏：细栏里的简写和经济区的按钮、齿轮、收起按钮，点击范围不小于 110、不重叠，都在安全区里面；队列让开齿轮那一竖条
	build.set_collapsed(true)
	await _frames(2)
	var bar_buttons: Array = build.minis + [econ.refresh_button, econ.lock_button, econ.level_block, econ.upgrade, build.get_node("Gear"), build.fold_button,
		build.debug_button]
	check_hits.call("备战页面收起后的细栏", bar_buttons)
	for control in bar_buttons:
		inside.call("细栏的 " + control.name, hit.call(control), safe)
	# 手机上拖动时的大图比较高，收起时会压到手牌区和卖出那一条：指针在左半边（大图在右边）、右半边各拖一次，不报错
	build.state.gain("tiger")
	build.refresh()
	var dragged: Node = build.board.hand_node.player_hand[0]
	build.board.start_drag(dragged)
	for x in [0.1, 0.5, 0.9]:
		build.board.drag_to(Vector2(view.size.x * x, build.board.hand_zone.get_center().y))
	if build.board.layer and build.board.layer.zones.any(func(z): return z.rect.size.x < 0 or z.rect.size.y < 0):
		fail.call("拖动层的区域让开大图后不应是负的宽")
	build.board.cancel_drag()
	var last_slot: CardSlot = build.slots[6]
	for button in [build.fold_button, build.debug_button]:
		if hit.call(button).intersects(Rect2(last_slot.global_position - last_slot.size / 2, last_slot.size).grow(-1)):
			fail.call("收起后队列应让开 %s" % button.name)
	build.set_collapsed(false)
	await _check_adventure_safe(build, view, safe, fail, hit, inside, check_hits)
	await _check_debug_safe(build, safe, inside, check_hits)
	GameSettings.dev_mode = dev_mode
	AdventureRun.current = null
	view.free()
	global_var.touch = touch
	SafeArea.simulated = {}


## 调试工具（手机）：调试控制台、选的面板（拿一张牌：筛选、开关、搜索框、第一排牌）：点击范围不小于 110、不重叠，都在安全区里面
func _check_debug_safe(build: Control, safe: Rect2, inside: Callable, check_hits: Callable) -> void:
	var console: DebugConsole = build.open_console()
	await _frames(2)
	var buttons: Array = console.find_children("*", "UiButton", true, false) + console.find_children("*", "HitButton", true, false)
	check_hits.call("调试控制台", buttons)
	for control in buttons:
		inside.call("调试控制台的 " + control.name, hit_rect_of(control), safe)
	var chooser: ItemChooser = console.open_cards()
	await _frames(2)
	var shown: Array = chooser.shown()
	var controls: Array = chooser.find_children("*", "FilterOption", true, false) + chooser.find_children("*", "HitButton", true, false) \
		+ chooser.find_children("*", "LineEdit", true, false) + shown.filter(func(b): return b.position.y == shown[0].position.y)
	check_hits.call("拿一张牌的面板", controls)
	for control in controls:
		inside.call("拿一张牌的面板的 " + control.name, hit_rect_of(control), safe)
	chooser.free()


## 手机上一个控件的点击范围（全局坐标；同 _check_safe_area 里的 hit）
func hit_rect_of(control: Control) -> Rect2:
	var r := Rect2(-control.hit_pad, control.size + control.hit_pad * 2) if control is HitButton else HitButton.hit_rect(control, true)
	return Rect2(control.global_position + r.position, r.size)


## 冒险模式新加的（手机）：选对手的一层、选天赋的弹窗（叉、收起、齿轮）、战斗结束的按钮、结算页、入口的对话框：
## 点击范围不小于 110、不重叠，都在安全区里面；天赋的叉不压住旁边的牌
func _check_adventure_safe(build: Control, view: SubViewport, safe: Rect2, fail: Callable, hit: Callable, inside: Callable, check_hits: Callable) -> void:
	var run: AdventureRun = build.run
	var state := run.player
	var pick: PickLayer = build.open_pick()
	await _frames(2)
	var pick_buttons: Array = ["Back", "Pick0", "Pick1"].map(func(n): return pick.find_child(n, true, false))
	check_hits.call("选对手的按钮", pick_buttons)
	for control in pick_buttons:
		inside.call("选对手的 " + control.name, hit.call(control), safe)
	pick.free()
	# 选天赋的弹窗：叉、收起、齿轮的点击范围不小于 110、不重叠，都在安全区里面；叉不压住旁边的牌，牌在安全区里面
	state.offer_talents(1)
	build.refresh()
	var layer: TalentLayer = build.open_talent()
	await _frames(3)
	var slots: Array = layer.slots
	var closes: Array = slots.filter(func(s): return s.has("close")).map(func(s): return s.close)
	if closes.size() != RunState.TALENT_SLOTS:
		fail.call("选天赋时每个位置应有叉")
	check_hits.call("选天赋的叉、收起、齿轮", closes + [layer.fold_button, layer.get_node("Gear")])
	inside.call("选天赋的收起", hit.call(layer.fold_button), safe)
	inside.call("选天赋的标题", layer._head.get_global_rect(), safe)
	inside.call("选天赋的齿轮", hit.call(layer.get_node("Gear")), safe)
	for i in slots.size():
		inside.call("天赋的牌", slots[i].card.get_global_rect(), safe)
		if layer.fold_button.get_global_rect().intersects(slots[i].card.get_global_rect()):
			fail.call("收起不应压住第 %d 张天赋卡" % [i + 1])
		if not slots[i].has("close"):
			continue
		inside.call("天赋的叉", hit.call(slots[i].close), safe)
		for j in slots.size():
			if j != i and hit.call(slots[i].close).intersects(slots[j].card.get_global_rect()):
				fail.call("第 %d 个天赋的叉压住了第 %d 张牌" % [i + 1, j + 1])
	layer.free()
	state.pending_talents.clear()
	# 战斗结束的按钮（输了：重来、继续）
	state.gain("soldier")
	state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, 0])
	run.foes[1].code = "erlang / erlang / erlang"
	run.pick_opponent(1)
	run.battle()
	var battle: Control = load("res://scenes/battle/battle.tscn").instantiate()
	battle.options = {"sim": run.fight.sim, "ending": build.battle_ending}
	view.add_child(battle)
	await _frames(2)
	battle.show_result(run.fight.sim.winner, "")
	await _frames(2)
	var ending: Array = battle._buttons.get_children()
	if ending.map(func(b): return String(b.name)) != ["Rewind", "Retry", "Continue"]:
		fail.call("输了应有调整阵容、重来这回合、继续三个按钮，实际 %s" % [ending.map(func(b): return b.name)])
	check_hits.call("战斗结束的按钮", ending + [battle.get_node("Gear")])
	for control in ending:
		inside.call("战斗结束的 " + control.name, hit.call(control), safe)
	battle.free()
	# 结算页、入口的对话框
	run.settle()
	run.end = "out"
	var summary := RunSummary.create(run, "user://none.json.gz")
	view.add_child(summary)
	await _frames(2)
	var summary_buttons: Array = ["MainMenu", "Record", "Again", "LineupCode", "Gear"].map(func(n): return summary.find_child(n, true, false))
	check_hits.call("结算页的按钮", summary_buttons)
	for control in summary_buttons:
		inside.call("结算页的 " + control.name, hit.call(control), safe)
	summary.free()
	var path := RunSave.path
	RunSave.path = TestFiles.path("safe_run.json")
	run.end = ""
	run.persist = true
	run._save()
	var box := SoloSelect.open(view)
	await _frames(2)
	var box_buttons: Array = ["NewRun", "Continue", "Close", "Levels", "Records"].map(func(n): return box.find_child(n, true, false))
	check_hits.call("单人模式的选择框", box_buttons)
	for control in box_buttons:
		inside.call("单人模式的选择框的 " + control.name, hit.call(control), safe)
	box.free()
	RunSave.clear()
	RunSave.path = path
	# 对局记录的列表、一局的页面：机器人打一局写一个记录
	var records := RunRecord.dir
	RunRecord.dir = TestFiles.path("records/safe")
	var played := AdventureRun.new(RunConfig.for_adventure(51))
	played.begin()
	RunRecord.begin(played)
	var bot := RunBot.new(played.player)
	while played.end == "":
		bot.play_round(played)
	var list := RecordList.new()
	view.add_child(list)
	while list.loading():
		await _frames(1)
	await _frames(1)
	var row: Node = list._rows.get_child(0)
	var list_buttons: Array = [list.find_child("Back", true, false), list.get_node("Gear"), row.find_child("Keep", true, false),
		row.find_child("Delete", true, false)]
	check_hits.call("对局记录的列表", list_buttons)
	for control in list_buttons:
		inside.call("对局记录的列表的 " + control.name, hit.call(control), safe)
	list.free()
	var record_page := RecordPage.create(RunRecord.dir.path_join(RunRecord.files()[0]))
	view.add_child(record_page)
	await _frames(3)
	var page_buttons: Array = [record_page.find_child("Back", true, false), record_page.get_node("Gear"),
		record_page.find_child("Share", true, false), record_page.find_child("Round1", true, false).find_child("Watch", true, false),
		record_page.find_child("Round2", true, false).find_child("Watch", true, false)]
	check_hits.call("一局的页面", page_buttons)
	for control in page_buttons:
		inside.call("一局的页面的 " + control.name, hit.call(control), safe)
	record_page.free()
	# 开发模式：看战斗下面叠着"从这里开始"
	GameSettings.dev_mode = true
	record_page = RecordPage.create(RunRecord.dir.path_join(RunRecord.files()[0]))
	view.add_child(record_page)
	await _frames(3)
	page_buttons = []
	for n in ["Round1", "Round2"]:
		var round_row: Node = record_page.find_child(n, true, false)
		page_buttons.append_array([round_row.find_child("Watch", true, false), round_row.find_child("PlayFrom", true, false)])
	check_hits.call("一局的页面（开发模式）", page_buttons)
	for control in page_buttons:
		inside.call("一局的页面（开发模式）的 " + control.name, hit.call(control), safe)
	record_page.free()
	GameSettings.dev_mode = false
	RunRecord.dir = records


## 紧凑模式：设置里的值和页面的布局（队列是不是紧凑卡）
func _expect_compact(scene: Node, on: bool, label: String) -> void:
	var board: Node = scene.get_node("advanced_card_manager") if scene.has_node("advanced_card_manager") else scene.get_node("board")
	if GameSettings.compact != on or board.lineup_look[1] != on:
		_failures.append("[smoke-compact] %s：紧凑模式应是 %s，实际设置 %s、队列 %s" % [label, on, GameSettings.compact, board.lineup_look[1]])


## 在页面的齿轮菜单里切紧凑模式：立刻存进设置文件
func _toggle_compact(page: Node) -> void:
	var menu: GameMenu = page.open_menu()
	var item: Button = menu.find_child("Compact", true, false)
	if item == null:
		_failures.append("[smoke-compact] %s 的菜单里应有紧凑模式" % page.name)
		menu.close()
		return
	var on := not GameSettings.compact
	item.pressed.emit()
	menu.close()
	GameSettings.load()
	if GameSettings.compact != on:
		_failures.append("[smoke-compact] 菜单里切了紧凑模式应立刻存进设置文件")


## 关卡选择的已通关样式和存档一致
func _check_cleared_tiles(select: Node, label: String) -> void:
	var ids: Array = LevelDB.all().keys()
	var tiles := select.find_children("*", "LevelTile", true, false)
	for i in tiles.size():
		if tiles[i].cleared != SaveData.is_cleared(ids[i]):
			_failures.append("[smoke-records] %s：关卡 %s 的已通关样式和存档不一致" % [label, ids[i]])


## 细看面板打开后紧接着在同一位置再点一下（双击的第二下）
func _second_tap(detail: CardDetail) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	detail._input(press)


## 模拟玩家把卡拖到某个格子（null 表示空白处：右列下面，不在任何区域里）：按下、移过去、松开
func _drag(setup: Node, card: Node, slot: Node) -> void:
	var cards: Node = setup.get_node("advanced_card_manager")
	cards.start_drag(card)
	cards.drag_to(slot.global_position if slot else Vector2(setup.size.x - 20, setup.size.y / 2))
	cards.finish_drag()


## 拖动层里亮着的区域和动作名：卡位按序号，一排按 target（"hand"、"remove"）；不画的区域（原来的卡位）不算
func _expect_zones(board: Node, slots: Array, expect: Dictionary, label: String) -> void:
	var got := {}
	if board.layer == null:
		_failures.append("[smoke-drag] %s：没有打开拖动层" % label)
		return
	for zone in board.layer.zones:
		if zone.style != "":
			got[slots.find(zone.target) if zone.target is CardSlot else zone.target] = zone.label
	if got != expect:
		_failures.append("[smoke-drag] %s：期望 %s，实际 %s" % [label, expect, got])


func _hand_card(setup: Node, id: String) -> Node:
	for card in setup.get_node("player_hand").player_hand:
		if (card.card_id if card.card_id else card.equip_id) == id:
			return card
	return null


## 模拟玩家点击：开始战斗 → 跳过 → 等结束 → 返回；开战速度是默认值，速度按钮按顺序循环。返回胜负
func _play_battle_and_return(manager: Node) -> int:
	await _frames(2)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	if battle_manager.battle_speed != GameSettings.speed:
		_failures.append("[smoke-battle] 开战速度应是默认的 %s×，实际 %s×" % [GameSettings.speed, battle_manager.battle_speed])
	# 默认速度在上面的设置里改成了 0.5×；按一圈速度按钮回到 0.5×
	var speed_button: Button = manager.get_node("main/Controls/SpeedButton")
	var shown: Array[String] = []
	for i in GameSettings.SPEEDS.size():
		battle_manager._on_speed_button_pressed()
		shown.append(speed_button.text)
	if shown != ["1×", "2×", "5×", "20×", "0.5×"] or battle_manager.battle_speed != 0.5:
		_failures.append("[smoke-battle] 速度按钮应按 1×、2×、5×、20×、0.5× 循环，实际 %s" % [shown])
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	battle_manager._on_skip_button_pressed()
	while battle_manager.winner == 0:
		await process_frame
	_check_replay(battle_manager, "smoke-battle")
	var winner: int = battle_manager.winner
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	return winner


## 冒险模式的战斗：开始、跳过，打完点结束时的一个按钮（名字是翻译 key 的最后一段：Continue、Rewind、Retry、End；
## End 的确认框点确定）；返回胜负，找不到这个按钮是 -1
func _finish_battle(manager: Node, button: String) -> int:
	await _frames(2)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	battle_manager._on_skip_button_pressed()
	while battle_manager.winner == 0:
		await process_frame
	var winner: int = battle_manager.winner
	var ui: Node = manager.get_node("main")
	var found: Node = ui._buttons.find_child(button, false, false)
	if found == null:
		return -1
	found.pressed.emit()
	await _frames(1)
	if is_instance_valid(ui):
		for dialog in ui.find_children("*", "Dialog", true, false):
			dialog._close(true)
	await _frames(3)
	return winner


## 主菜单点"单人模式"，返回弹出来的选择框（SoloSelect）
## 能点开细看的头像（UnitPortrait.unit，带着 unit 的标记）
func units_in(node: Node) -> Array:
	return node.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("unit"))


## 点一下头像（按下、松开）：打开的细看面板（在 page 里找；没打开是 null）
func tap_unit(portrait: Control, page: Node) -> CardDetail:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.global_position = portrait.get_global_rect().get_center()
		portrait.gui_input.emit(click)
	var details := page.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
	return details[0] if details.size() == 1 else null


## 头像点开的细看面板对不对：角色带着装备、标签是记着的（认得的）
func unit_detail_ok(detail: CardDetail, unit: Array) -> bool:
	var tags := {"card": unit[2] if unit.size() > 2 else [], "equip": unit[3] if unit.size() > 3 else []}
	return detail != null and [detail.card_id, detail.equip_id, detail.tags] == [unit[0], unit[1], tags]


func solo_box(manager: Node) -> SoloSelect:
	manager.get_node("MenuScene")._on_single_mode_pressed()
	var boxes := manager.find_children("*", "SoloSelect", true, false)
	return boxes[-1] if boxes else null


## 单人模式的选择框里点冒险的按钮（Start、Continue、NewRun；存着的一局能继续时 NewRun 还要确认，confirm 为真时点"放弃并开始"）
func press_adventure(manager: Node, button: String, confirm := false) -> void:
	var box := solo_box(manager)
	box.find_child(button, true, false).pressed.emit()
	if confirm:
		await _frames(1)
		for dialog in box.find_children("*", "Dialog", true, false):
			dialog._close(true)
	await _frames(3)


## 单人模式的选择框里点闯关，进关卡选择（真的按下、松开，走 TilePanel 的点击）
func open_levels(manager: Node) -> void:
	click_tile(solo_box(manager).find_child("Levels", true, false))
	await _frames(2)


## 点一下一块能点的底板（TilePanel）：在中间按下、松开
func click_tile(tile: TilePanel) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.global_position = tile.get_global_rect().get_center()
		tile._gui_input(click)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _finish() -> void:
	for e in _catcher.errors:
		_failures.append("运行错误：" + e)
	if _failures.is_empty():
		print("全部通过")
		quit(0)
	else:
		for f in _failures:
			printerr(f)
		printerr("失败 %d 项" % _failures.size())
		quit(1)


func _on_timeout() -> void:
	printerr("超时（%d 秒）：可能有协程因错误中断" % TIMEOUT_SEC)
	for e in _catcher.errors:
		printerr("运行错误：" + e)
	quit(1)
