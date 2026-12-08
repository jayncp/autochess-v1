extends SceneTree
## 每条天赋填好数的说明（中文）写成 JSON：{id: 说明}，填法是游戏里的 TalentDB.desc。
## just talents 生成实装表时用它，表里的说明和游戏里的是同一个函数填的（tools/autochess_tools/talents.py）。
## 用法：godot --headless --path . --script res://cli/talent_descs.gd -- <输出.json>


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("用法：-- <输出.json>")
		quit(1)
		return
	TranslationServer.set_locale("zh_CN")
	var descs := {}
	for id in TalentDB.all():
		descs[id] = TalentDB.desc(id)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(descs, "", false))
	file.close()
	quit()
