class_name RecordFiles
## 对局记录的文件规矩，冒险的（RunRecord）和多人的（VersusRecord）共用：正在打的 current.json、打完的
## <结束的时间>-<结果>[-<第几局>][-keep].json.gz，起名、排序、"留着"、清理、压缩读写，核对时的比较。位置见 docs/design/save-data.md 第 5 节。
## 记录都是 {header, rounds}，文件头里要有 format、end、ended；里面别的字段各自定。目录由调用的一方给。

## 留最近几局（标记了"留着"的不算）
const LIMIT := 100
const CURRENT := "current.json"
const SUFFIX := ".json.gz"
## 标记了"留着"的文件名在 SUFFIX 前面加这个
const KEEP := "-keep"
## 读一个压缩的记录最多解出多少字节（别人给的文件）
const MAX_SIZE := 64 << 20
## 只读文件头时最多解出多少字节、一次解多少
const HEAD_SIZE := 256 << 10
const CHUNK := 4096


static func current_path(dir: String) -> String:
	return dir.path_join(CURRENT)


## 目录里打完的记录的文件名（按文件名排，新的在前；正在打的 current.json 不算）
static func files(dir: String) -> Array:
	if not DirAccess.dir_exists_absolute(dir):
		return []
	var names := Array(DirAccess.get_files_at(dir)).filter(func(name: String): return name.ends_with(SUFFIX))
	names.sort_custom(func(a: String, b: String): return _order(a) > _order(b))
	return names


## 排序用：[结束的时间（到分钟）, 同一分钟里的第几局]。文件名是 <时间>-<结果>[-<第几局>][-keep]，同一分钟的第一局不写第几局
static func _order(name: String) -> Array:
	var parts := name.trim_suffix(SUFFIX).trim_suffix(KEEP).split("-")
	var n := int(parts[-1]) if parts.size() > 3 and parts[-1].is_valid_int() else 1
	return [name.left(13), n, name]


## 留最近 LIMIT 局（按文件名排，前面是结束的时间），更早的删掉；标记了"留着"的不删、不算
static func prune(dir: String) -> void:
	for name in files(dir).filter(func(name: String): return not kept(name)).slice(LIMIT):
		DirAccess.remove_absolute(dir.path_join(name))


## 一个记录（文件名或路径）标记了"留着"没有
static func kept(path: String) -> bool:
	return path.get_file().trim_suffix(SUFFIX).ends_with(KEEP)


## 标记、取消"留着"：改文件名。返回改完的路径（已经是这样就是原来的；改不了是 ""）
static func set_kept(path: String, on: bool) -> String:
	if kept(path) == on:
		return path
	var base := path.trim_suffix(SUFFIX)
	var target := (base + KEEP if on else base.trim_suffix(KEEP)) + SUFFIX
	if FileAccess.file_exists(target) or DirAccess.rename_absolute(path, target) != OK:
		return ""
	return target


## 写成正式文件（<结束的时间>-<结果>.json.gz，同一分钟已经有记录时加 -2、-3……），删掉 current.json，留最近 LIMIT 局；
## keep 为真时文件名直接带 -keep，不删 current.json、不清理。没有回合的不写。返回文件路径，没写是 ""
static func store(dir: String, record: Dictionary, keep := false) -> String:
	if not keep and FileAccess.file_exists(current_path(dir)):
		DirAccess.remove_absolute(current_path(dir))
	if record.rounds.is_empty():
		return ""
	var stamp: String = record.header.ended.replace("-", "").replace(":", "").replace("T", "-").left(13)
	# 同一分钟已经有记录（不管结果）：接着数第几局，排序时在它们后面
	var n := 0
	for name in files(dir):
		if name.left(13) == stamp:
			n = maxi(n, _order(name)[1])
	var base := dir.path_join("%s-%s" % [stamp, record.header.end])
	var path := (base if n == 0 else "%s-%d" % [base, n + 1]) + (KEEP if keep else "") + SUFFIX
	JsonIO.write(path, JSON.stringify(record).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	if not keep:
		prune(dir)
	return path


## 一个文件的文字（.gz 的先解压）；没有是 ""
static func text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var bytes := FileAccess.get_file_as_bytes(path)
	if path.ends_with(".gz"):
		bytes = bytes.decompress_dynamic(MAX_SIZE, FileAccess.COMPRESSION_GZIP)
	return bytes.get_string_from_utf8()


## 从 JSON 的文字读一个任何格式的记录（有文件头和回合就算），整数变回整数；不是记录是 {}
static func parse_any(content: String) -> Dictionary:
	var parsed = JsonIO.parse(content)
	if not (parsed is Dictionary and parsed.get("header") is Dictionary and parsed.get("rounds") is Array):
		return {}
	return JsonIO.ints(parsed)


## 只读一个压缩的记录的文件头（列表用：多人的一局解开有几 MB，不用整个读）：文件头写在最前面（JSON 的键按字母排），
## 解到回合开始的地方就停。没有、读不了、不是记录是 {}
static func read_header(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var packed := FileAccess.get_file_as_bytes(path)
	if packed.size() < 2 or packed.decode_u16(0) != 0x8b1f:  # 不是 gzip（免得引擎报错）
		return {}
	var stream := StreamPeerGZIP.new()
	if stream.start_decompression(false, CHUNK * 4) != OK:
		return {}
	var out := PackedByteArray()
	var mark := ',"rounds":['.to_utf8_buffer()
	var at := 0
	while at < packed.size() and out.size() < HEAD_SIZE:
		var put := stream.put_partial_data(packed.slice(at, at + CHUNK))
		if put[0] != OK:
			return {}
		at += put[1]
		var ready := stream.get_available_bytes()
		if ready == 0:
			if put[1] == 0:
				return {}
			continue
		out.append_array(stream.get_data(ready)[1])
		var end := _find(out, mark, out.size() - ready - mark.size())
		if end >= 0:
			var parsed = JsonIO.parse(out.slice(0, end).get_string_from_utf8() + "}")
			return JsonIO.ints(parsed.header) if parsed is Dictionary and parsed.get("header") is Dictionary else {}
	return {}


## bytes 里从 from 起第一处 mark 的位置，没有是 -1。文字里的引号都写成 \"，所以找到的一定是键
static func _find(bytes: PackedByteArray, mark: PackedByteArray, from: int) -> int:
	var i := bytes.find(mark[0], maxi(from, 0))
	while i >= 0:
		if bytes.slice(i, i + mark.size()) == mark:
			return i
		i = bytes.find(mark[0], i + 1)
	return -1


## 记一笔操作：操作名、参数，操作针对的牌、天赋或事件（第一件事里的 card、talent、event、source：买的、卖的、摆的牌，用的效果牌，
## 选的牌和它从哪来（卡包、天赋、置换、事件），选的、删的天赋，选的、办的事件）
static func entry(op: String, args: Array, events: Array) -> Dictionary:
	var made := {"op": op, "args": args.duplicate(true)}
	if events:
		for key in ["card", "talent", "event", "source"]:
			var id = events[0].get(key)
			if id is String and id != "":
				made[key] = id
	return made


## BattleSim 的阵容（[[角色, 装备, 角色的标签, 装备的标签], ...]，标签可以不给）写成记录里的单位：每个一项 {card, equip, tags, equip_tags}
static func units(lineup: Array) -> Array:
	return lineup.map(func(unit): return {"card": unit[0], "equip": unit[1], "tags": unit[2] if unit.size() > 2 else [],
		"equip_tags": unit[3] if unit.size() > 3 else []})


## 记录里的阵容读成 BattleSim 的格式 [角色, 装备, 角色的标签, 装备的标签]
static func lineup_of(record_units: Array) -> Array:
	return record_units.map(func(unit): return [unit.card, unit.equip, unit.tags, unit.equip_tags])


## 比较用：经过一次 JSON（整数、小数一样看待），键排好序
static func norm(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value)), "", true)


## 本地时间，如 2026-12-10T21:35:02
static func now() -> String:
	return Time.get_datetime_string_from_system()


static func platform() -> String:
	return "mobile" if OS.has_feature("mobile") else "pc"
