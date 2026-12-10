class_name JsonIO
## JSON 的读写里几处共用的小工具（数据文件、存档、对局记录）：整数变回整数、解析、先写 .tmp 再改名、读带版本号的文件、
## 随机数的存和读。


## 经过 JSON 的整数（读回来都是小数）变回整数，字典、数组里的逐层换；不是整数的小数（0.45、星级的倍数）留着，
## 很大的数不动（64 位的随机数状态存成文字，不走这里）
static func ints(value: Variant) -> Variant:
	if value is float and value == floorf(value) and absf(value) < 1e15:
		return int(value)
	if value is Array:
		return value.map(ints)
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = ints(value[key])
		return out
	return value


## 解析 JSON 的文字（不往控制台报错）；不是合法的 JSON 是 null
static func parse(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


## 写一个文件：先写 path.tmp 再改名成 path，写到一半出错时原来的文件还在；backup 为真时原来的文件先改名成 .bak
## （存档：正式文件读不了时读它）。写不成报警告
static func write(path: String, bytes: PackedByteArray, backup := false) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null or not file.store_buffer(bytes):
		push_warning("写入失败：%s" % temp)
		return
	file.close()
	if backup and FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	DirAccess.rename_absolute(temp, path)


## 读一个带版本号的 JSON 文件（存档）：没有、不是合法的 JSON、不是字典、没有不小于 1 的版本号（version）时是 null；版本号换成整数
static func read_versioned(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var data = parse(FileAccess.get_file_as_string(path))
	if not (data is Dictionary and data.get("version") is float and data.version >= 1):
		return null
	data.version = int(data.version)
	return data


## 随机数写成 {seed, state}：64 位的整数 JSON 存不下，写成文字
static func save_rng(rng: RandomNumberGenerator) -> Dictionary:
	return {"seed": str(rng.seed), "state": str(rng.state)}


## 按 save_rng 的结果恢复随机数（经过 JSON 的也行）：先给种子，再给状态
static func load_rng(rng: RandomNumberGenerator, data: Dictionary) -> void:
	rng.seed = str(data.seed).to_int()
	rng.state = str(data.state).to_int()
