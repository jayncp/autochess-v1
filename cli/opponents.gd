extends SceneTree
## 冒险模式的对手库（data/opponents.json，just balance lobby opponents 生成）按档、体系列出来，卡名是中文（just opponents）。
## 阵容码在文件里用英文 id 写，这里用 LineupCode 读进来再用当前语言写出来。
## 用法：just opponents [档 …]（不给就全部列出）

const SYSTEMS := {"corrode": "腐蚀", "shield": "盾", "rage": "狂暴", "rally": "集结", "inspire": "振奋支援", "assist": "协战",
	"lethal": "致命", "big": "大", "mixed": "混搭"}


func _initialize() -> void:
	var only := Array(OS.get_cmdline_user_args()).map(func(a): return int(a))
	var library := RunConfig.load_opponents()
	var tiers := {}
	for foe in library:
		if only.is_empty() or foe.tier in only:
			if not tiers.has(foe.tier):
				tiers[foe.tier] = {}
			if not tiers[foe.tier].has(foe.system):
				tiers[foe.tier][foe.system] = []
			tiers[foe.tier][foe.system].append(LineupCode.write(AdventureRun.lineup_of(foe.code)))
	print("冒险模式的对手库：%d 套" % library.size())
	var keys := tiers.keys()
	keys.sort()
	for tier in keys:
		var count := 0
		for system in tiers[tier]:
			count += tiers[tier][system].size()
		print("\n第 %d 档（%d 套）" % [tier, count])
		for system in tiers[tier]:
			print("  %s（%s）" % [SYSTEMS.get(system, system), system])
			for code in tiers[tier][system]:
				print("    " + code)
	quit()
