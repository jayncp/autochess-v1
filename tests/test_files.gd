extends RefCounted
## 测试、截图用的临时文件（设置、进度、一局的存档、对局记录）都放在 user://<前缀>_<进程号>/ 里：
## 两个 Godot 进程同时跑测试（或者一边测试一边截图）不会互相覆盖，也不读写玩家的存档。开始时 reset，跑完 remove 整个删掉。
## 用法：const TestFiles := preload("res://tests/test_files.gd")，TestFiles.path("run.json")


## 这个进程的临时目录，前缀是 test（测试）或 capture（截图）
static func dir(prefix := "test") -> String:
	return "user://%s_%d" % [prefix, OS.get_process_id()]


## 临时目录里的一个文件（或子目录）
static func path(name: String, prefix := "test") -> String:
	return dir(prefix).path_join(name)


## 清空临时目录（没有就建一个）
static func reset(prefix := "test") -> void:
	remove(prefix)
	DirAccess.make_dir_recursive_absolute(dir(prefix))


## 写一个文件（测试里造坏的存档、设置）
static func write(path: String, text: String) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


## 整个删掉
static func remove(prefix := "test") -> void:
	if DirAccess.dir_exists_absolute(dir(prefix)):
		_remove_tree(dir(prefix))


static func _remove_tree(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder):
		_remove_tree(folder.path_join(sub))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
