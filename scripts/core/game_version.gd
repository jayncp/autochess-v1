class_name GameVersion
## 游戏的版本号和数据的指纹（规则见 docs/decisions.md、docs/design/save-data.md 第 5 节）。
## - 版本号在项目设置里（application/config/version），手动改：每个阶段性成果加中间一位，中间的试玩包加最后一位；
## - 数据的指纹：九个数据文件内容的校验值（SHA-256 的前 16 位十六进制），第一次用到时算一次，之后不变（游戏运行中数据不会变）。
##   文字、卡图、界面不算。对局记录按它判断能不能重演、重看战斗。

## 算指纹的数据文件（res://data/<名字>.json，按这个顺序）：冒险模式一局用到的数据都在里面（闯关的 levels 不算）
const DATA_FILES := ["cards", "awakened", "derived", "talents", "items", "events", "economy", "adventure", "opponents"]

## 多人另外用到的数据文件：进房间核对的指纹在上面那几个之后再加这两个
const VERSUS_FILES := ["versus_economy", "versus"]

static var _fingerprint := ""
static var _versus_fingerprint := ""


## 游戏的版本号，如 0.2.0
static func number() -> String:
	return ProjectSettings.get_setting("application/config/version", "")


## 数据的指纹：每个文件的名字、长度和内容依次算进去
static func fingerprint() -> String:
	if _fingerprint == "":
		_fingerprint = _hash_files(DATA_FILES)
	return _fingerprint


## 多人的数据的指纹（进房间时核对）：冒险的那几个文件再加多人的
static func versus_fingerprint() -> String:
	if _versus_fingerprint == "":
		_versus_fingerprint = _hash_files(DATA_FILES + VERSUS_FILES)
	return _versus_fingerprint


static func _hash_files(names: Array) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	for name in names:
		var bytes := FileAccess.get_file_as_bytes("res://data/%s.json" % name)
		hashing.update(("%s %d\n" % [name, bytes.size()]).to_utf8_buffer())
		hashing.update(bytes)
	return hashing.finish().hex_encode().left(16)
