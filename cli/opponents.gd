extends SceneTree
## 冒险模式的对手库（data/opponents.json，just balance trial export 生成）按强度分的段（每段 1 分）和类别列出来，卡名是中文（just opponents）。
## 阵容码在文件里用英文 id 写，这里用 LineupCode 读进来再用当前语言写出来。
## 用法：just opponents（只列每段两类各有几套）；just opponents 段 …（段是强度分取整后的下限，如 -3 是 [-3, -2)，列出这几段的阵容）

const Common := preload("res://cli/common.gd")


func _initialize() -> void:
	var only := Array(OS.get_cmdline_user_args()).map(func(a): return int(a))
	var library := RunConfig.load_opponents()
	var segments := {}
	for kind in RunConfig.OPPONENT_KINDS:
		for foe in library[kind]:
			var segment := floori(foe.rating)
			if not segments.has(segment):
				segments[segment] = {"meta": [], "built": []}
			segments[segment][kind].append(foe)
	print("冒险模式的对手库：均衡的 %d 套、凑出来的 %d 套" % [library.meta.size(), library.built.size()])
	var keys := segments.keys()
	keys.sort()
	for segment in keys:
		var group: Dictionary = segments[segment]
		print("%s[%d, %d)：均衡的 %d 套、凑出来的 %d 套" % ["\n" if only else "", segment, segment + 1, group.meta.size(), group.built.size()])
		if not segment in only:
			continue
		for kind in RunConfig.OPPONENT_KINDS:
			print("  %s" % Common.KINDS[kind])
			for foe in group[kind]:
				print("    %6.2f  %s" % [foe.rating, LineupCode.write(AdventureRun.lineup_of(foe.code))])
	quit()
