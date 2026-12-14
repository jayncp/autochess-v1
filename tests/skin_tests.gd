extends RefCounted
## 皮肤（SkinDB，docs/design/adventure.md 第 11.2 节）：旧存档没有皮肤时是空的；按条件发（第一次通关、补发、教学关全部通关）；
## 用钻石买（够、不够、已经有、要条件）；换上和换回原版（只能换这张卡的、有了的）；取卡图按用着的皮肤（觉醒牌同一张），
## 指定皮肤取图；存档读写往返、版本不变。
## 由 run_tests.gd 调用；进度存档是入口设好的这个进程的临时目录里的，做完删掉、读回空的。

const TestFiles := preload("res://tests/test_files.gd")

var failures: Array[String] = []
var _groups := 0


func run() -> Array[String]:
	_test_grant()
	_test_buy_and_use()
	_test_art()
	_clear()
	SaveData.load()
	print("皮肤：%d 组" % _groups)
	return failures


## 旧存档（没有皮肤）：照常读，什么都没有；第一次通关简单发九天玄凤，再问不重复；先通关、后有皮肤的（存档里只有通关次数）也按条件发；
## 教学关：最后一关通关时发精灵公主-校服（LevelDB.clear 带回来），先通关、后有这条的（存档里只有通关记录）启动时补发
func _test_grant() -> void:
	_groups += 1
	_write({"version": 1, "levels": {}, "adventure": {"medium": {"played": 3, "cleared": 1, "best": 20}}, "diamonds": 5})
	_same([SaveData.skins_owned(), SaveData.skin_using("erlang"), SkinDB.using("erlang"), SaveData.notice], [[], "", "", ""], "旧存档没有皮肤：空的")
	_same([SkinDB.grant(), SkinDB.grant()], [["erlang.ink"], []], "中等通关过：补发二郎真君，再问不重复")
	SaveData.note_clear("easy")
	_same([SkinDB.grant(), SkinDB.owns("monkey_king.ink"), SkinDB.owns("elf_princess.uniform")], [["phoenix.ink"], false, false],
		"简单第一次通关发九天玄凤；困难没通关、教学关没打完的不发")
	SaveData.load()
	_same([SaveData.skins_owned(), int(_read().version)], [["erlang.ink", "phoenix.ink"], SaveData.VERSION], "写进存档、版本不变")
	var tutorial := LevelDB.in_group("tutorial")
	var got := []
	for id in tutorial:
		got.append(LevelDB.clear(id).skins)
	_same(got, tutorial.map(func(id): return ["elf_princess.uniform"] if id == tutorial[-1] else []), "教学关打完最后一关时发精灵公主-校服")
	_same([SkinDB.using("elf_princess"), SaveData.diamonds(), LevelDB.clear(tutorial[-1]).skins], ["", 5 + tutorial.size(), []], "不自动换上；每关 1 个钻石；再通关不再发")
	var cleared := {}
	for id in tutorial:
		cleared[id] = {"cleared": true, "first_cleared": "2026-12-01T10:00:00"}
	_write({"version": 1, "levels": cleared})
	_same(SkinDB.grant(), ["elf_princess.uniform"], "先通关、后有这条的：启动时补发")


## 买：钻石够就扣、记下（不自动换上）；已经有、要条件、钻石不够的买不了，什么都不改。换上：只能换这张卡的、有了的；"" 换回原版；
## 存档里记着认不得的、别的卡的、没有的皮肤时当原版
func _test_buy_and_use() -> void:
	_groups += 1
	_write({"version": 1, "levels": {}, "adventure": {}, "diamonds": 25, "skins": {"owned": ["phoenix.ink"], "using": {}}})
	_same([SkinDB.price("tiger.girl"), SkinDB.price("erlang.ink")], [20, 0], "价格")
	_same(["tiger.girl", "phoenix.ink", "erlang.ink"].map(SkinDB.can_buy), ["", "owned", "not_for_sale"], "能不能买")
	_same([SkinDB.buy("tiger.girl"), SaveData.diamonds(), SkinDB.owns("tiger.girl"), SkinDB.using("tiger")], [true, 5, true, ""], "买：扣 20、有了、不自动换上")
	_same([SkinDB.can_buy("soldier.girl"), SkinDB.buy("soldier.girl"), SkinDB.buy("tiger.girl"), SaveData.diamonds()], ["poor", false, false, 5],
		"钻石不够、已经有的买不了")
	SkinDB.use("tiger", "soldier.girl")
	SkinDB.use("soldier", "soldier.girl")
	_same([SkinDB.using("tiger"), SkinDB.using("soldier")], ["", ""], "别的卡的、没有的换不上")
	SkinDB.use("tiger", "tiger.girl")
	SaveData.load()
	_same([SkinDB.using("tiger"), SaveData.skins_owned(), SaveData.diamonds()], ["tiger.girl", ["phoenix.ink", "tiger.girl"], 5], "换上了，存档读回来一样")
	SkinDB.use("tiger", "")
	_same(SkinDB.using("tiger"), "", "换回原版")
	_write({"version": 1, "levels": {}, "skins": {"owned": ["phoenix.ink", "gone.ink"], "using": {"phoenix": "gone.ink", "tiger": "phoenix.ink", "erlang": 3}}})
	_same([SkinDB.using("phoenix"), SkinDB.using("tiger"), SkinDB.using("erlang")], ["", "", ""], "认不得的、别的卡的、写错的当原版")


## 取卡图：按用着的皮肤（觉醒牌同一张），没换的是原版；指定皮肤取图不看用着的
func _test_art() -> void:
	_groups += 1
	_write({"version": 1, "levels": {}, "skins": {"owned": ["tiger.girl"], "using": {"tiger": "tiger.girl"}}})
	var skin := "res://assets/skins/tiger/girl.png"
	var original := "res://assets/cards/tiger.png"
	var awakened := CardDB.awakened_id("tiger")
	_same([CardArt.art("tiger").resource_path, CardArt.art(awakened).resource_path, CardArt.art("soldier").resource_path],
		[skin, skin, "res://assets/cards/soldier.png"], "按用着的皮肤取图，觉醒牌同一张")
	_same([CardArt.skin_art("tiger", "").resource_path, CardArt.skin_art("soldier", "soldier.girl").resource_path], [original, "res://assets/skins/soldier/girl.png"],
		"指定皮肤取图")
	var face := CardFace.new()
	face.show_cards("tiger", "")
	var shown := []
	for pinned in [null, "", "tiger.girl"]:
		face.skin = pinned
		shown.append(face.art_texture("tiger").resource_path)
	_same(shown, [skin, original, skin], "卡面：用着的、指定原版、指定皮肤")
	face.free()


func _write(data: Dictionary) -> void:
	_clear()
	TestFiles.write(SaveData.path, JSON.stringify(data))
	SaveData.load()


func _clear() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(SaveData.path + suffix):
			DirAccess.remove_absolute(SaveData.path + suffix)


func _read() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))


func _same(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		failures.append("[skin] %s：%s，应为 %s" % [label, actual, expected])
