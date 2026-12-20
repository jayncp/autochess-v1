extends "res://tests/page_harness.gd"
## 回放检查：战斗场景最后显示的局面和 BattleSim 的结果一致。
## 覆盖动画播完、僵持压缩、动画中途跳过三种情况（高速播放）
## 战斗场景最后的局面和 BattleSim 一致的检查（_check_replay）在 page_harness.gd，冒烟流程打完每一场也用它。
## 由 run_tests.gd 调用，在测试卡加进来之后。

## 回放开头的停顿（battle_manager.PACE.start），不属于任何时点
const PACE_START := 0.4


func run_all() -> void:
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
		# 觉醒牌：多结算两次、多触发两轮、下三位获得、清除对方前三位
		["awakened", [["forest_archer_awakened", ""], ["spider_lily_awakened", ""], ["tiger", ""], ["tiger", ""], ["soldier", ""], ["pixie", ""]],
			[["medusa_awakened", ""], ["panda_hero_awakened", ""], ["tiger", ""], ["soldier", ""]], -1,
			["again-twice", "round-twice", "grant-three", "clear_skills-three"]],
		# 触发时造成伤害：二郎真君自己交战时振奋，别人入场振奋也打；被庇护挡下的一下
		["trigger-damage", [["angel", ""], ["erlang", ""]], [["paladin", ""], ["tiger", ""], ["soldier", ""]], -1,
			["on_trigger_damage", "on_trigger_damage@shelter"]],
		# 致命：眼镜王蛇入场击杀将军，将军同一个时点里集结加了战斗力也不复活（卡面一直写 −∞）；之后对撞击杀士兵
		["lethal", [["king_cobra", ""]], [["general", ""], ["soldier", ""]], -1, ["execute", "killed-buff", "lethal"]],
		# 财富：战前、入场、交战三种时机，角色和装备都有
		["wealth", [["mimic", ""], ["golden_elf", "clover"], ["leopard", "necklace"]], [["soldier", "ring"], ["tiger", ""], ["fortune_god", ""]], -1,
			["wealth"]],
	]
	for c in cases:
		if c.size() > 4:
			var seen := _event_marks(BattleSim.simulate(c[1], c[2]).events)
			for mark in c[4]:
				if mark not in seen:
					failures.append("[replay-%s] 阵容里没有出现 %s，换一个阵容" % [c[0], mark])
	for c in cases:
		var scene: Node = load("res://scenes/battle/battle.tscn").instantiate()
		scene.options = {"lineups": {1: c[1], 2: c[2]}}
		runner.root.add_child(scene)
		var battle_manager: Node = scene.get_node("battle_manager")
		battle_manager.battle_speed = 1000.0
		battle_manager._on_start_battle_pressed_battle()
		if c[3] >= 0:
			await _frames(c[3])
			battle_manager._on_skip_button_pressed()
		while battle_manager.winner == 0:
			await runner.process_frame
		if c[3] >= 0 and not battle_manager.have_been_skipped:
			failures.append("[replay-%s] 战斗在跳过之前就播完了，没测到中途跳过" % c[0])
		_check_replay(battle_manager, "replay-" + c[0])
		# 结束（含跳过）后不留下飘字和亮起的技能方块、特殊技能栏
		await runner.process_frame
		var lit: Array = (battle_manager.player_battle_fields[1] + battle_manager.player_battle_fields[2]).filter(
			func(card): return card.face.firing_skill != "" or card.face.firing_special)
		if scene.get_node("badges").get_child_count() > 0 or not lit.is_empty():
			failures.append("[replay-%s] 结束后还有飘字或亮起的卡" % c[0])
		scene.free()
	await _check_skip_keeps_shelter()
	_check_measuring(cases[-1])
	print("回放检查：%d 条" % (cases.size() + 2))


## 事件日志里出现了哪些新机制（回放检查用来确认阵容覆盖到）
func _event_marks(events: Array) -> Array:
	var marks := {}
	var killed := {}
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
				if f.shelter:
					marks[f.source + "@shelter"] = true
			if f.has("halved"):
				marks["halved"] = true
		# 致命：对撞击杀；被击杀之后同一个时点里又加了战斗力
		for f in e.get("effects", []):
			if f.get("lethal", false) and not f.shelter:
				killed[f.unit] = true
				if e.type == "clash":
					marks["lethal"] = true
			elif f.kind == "buff" and killed.has(f.unit):
				marks["killed-buff"] = true
		if e.type == "clash":
			for k in 2:
				var attacker: Dictionary = _unit_info(events, e.effects[1 - k].by)
				if attacker.special_skills.has("lethal") and not e.effects[1 - k].get("lethal", false):
					marks["immune"] = true
		# 觉醒牌：一个持有者带来的第二次多结算、第三轮；一下清除、获得了三位（前三位、下三位）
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
				marks[e.skill + "-three"] = true
	return marks.keys()


func _unit_info(events: Array, uid: String) -> Dictionary:
	for u in events[0].p1 + events[0].p2:
		if u.uid == uid:
			return u
	return {}


## 测回放时长（cli/replay_time.gd）：不真的等，一次播完，记下时长和每个时点；最后的局面照样和 BattleSim 一致
func _check_measuring(c: Array) -> void:
	var scene: Node = load("res://scenes/battle/battle.tscn").instantiate()
	scene.options = {"lineups": {1: c[1], 2: c[2]}}
	runner.root.add_child(scene)
	var battle_manager: Node = scene.get_node("battle_manager")
	battle_manager.battle_speed = 1.0
	battle_manager.measuring = true
	battle_manager._on_start_battle_pressed_battle()
	var total := 0.0
	for key in battle_manager.measured:
		total += battle_manager.measured[key]
	var steps: float = battle_manager.measured_steps.reduce(func(sum, step): return sum + step[1], 0.0)
	if battle_manager.winner == 0 or total <= 0 or absf(steps + PACE_START - total) > 0.01:
		failures.append("[replay-measuring] 测时长应一次播完、各时点加起来等于总时长：胜负 %s，总 %.2f，时点 %.2f" % [battle_manager.winner, total, steps])
	else:
		_check_replay(battle_manager, "replay-measuring")
	scene.free()


## 播放途中跳过：已经播放过的庇护消耗不能在最终局面里重复扣。
## 淤泥怪的腐蚀和交战各消耗一层，庇护3 最后剩 1
func _check_skip_keeps_shelter() -> void:
	var scene: Node = load("res://scenes/battle/battle.tscn").instantiate()
	scene.options = {"lineups": {1: [["t_sludge", ""]], 2: [["t_shelter_3", ""]]}}
	runner.root.add_child(scene)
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
		failures.append("[replay-skip-shelter] 跳过后应显示庇护1，实际 %s" % shown)
	scene.free()
