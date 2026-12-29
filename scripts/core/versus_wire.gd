class_name VersusWire
## 多人联机的协议（docs/plans/multiplayer.md 3.2，消息的表在那里）：协议的版本、进房间核对的四个版本、
## 座位状态的校验值、"只发变化"怎么写怎么合。都是纯函数，房主和客户端共用。
## 改了消息的种类、字段或者意思，PROTOCOL 加一。

const PROTOCOL := 4
## 心跳：隔几秒发一次、几秒没收到算断了
const BEAT := 2.0
const LOST := 6.0


## 这台设备的四个版本
static func versions() -> Dictionary:
	return {"game": GameVersion.number(), "data": GameVersion.versus_fingerprint(), "battle": BattleSim.VERSION, "protocol": PROTOCOL}


## 对面的版本和这里差在哪：[{what: game、data、battle、protocol, host, client}]，都一样是空的。平时是房主核对客户端的；
## 客户端看广播里房主的版本时 from_host 是真（host 是对面的，client 是这里的）
static func differences(theirs: Dictionary, from_host := false) -> Array:
	var ours := versions()
	return ours.keys().filter(func(k): return not is_same(ours[k], theirs.get(k))).map(func(k):
		return {"what": k, "host": theirs.get(k) if from_host else ours[k], "client": ours[k] if from_host else theirs.get(k)})


## differences 里哪一边旧："host"、"client"；只有数据不一样（指纹看不出先后）是 ""。先看游戏的版本，再看协议、战斗规则
static func older(differs: Array) -> String:
	for what in ["game", "protocol", "battle"]:
		for d in differs:
			if d.what != what:
				continue
			var order := 0
			if what == "game":
				if d.host is String and d.client is String:
					order = UpdateNotes.compare(d.host, d.client)
					if order == 0:  # 0.4.0-alpha 比 0.4.0 旧
						order = int("-" in d.client) - int("-" in d.host)
			elif d.host is int and d.client is int:
				order = d.host - d.client
			if order:
				return "client" if order > 0 else "host"
	return ""


## 一个座位的状态（VersusView.private_state：两边都有的那部分）的校验值：键排好序、整数和一样大的小数算一样，编成字节再算
static func check(state: Dictionary) -> int:
	return hash(var_to_bytes(_plain(state)))


static func _plain(value: Variant) -> Variant:
	if value is Dictionary:
		var keys: Array = value.keys()
		keys.sort()
		return keys.map(func(k): return [k, _plain(value[k])])
	if value is Array:
		return value.map(_plain)
	return JsonIO.ints(value)


## 从 old 变成 new 的变化：[[路径, 新的值], …]，路径是一层层的键和下标。字典逐个键比；数组里是字典、长短没变的逐个比；别的整个换。
static func diff(old: Variant, new: Variant, path: Array = [], out: Array = []) -> Array:
	if old == new:
		return out
	if old is Dictionary and new is Dictionary and old and new.has_all(old.keys()):
		for key in new:
			if old.has(key):
				diff(old[key], new[key], path + [key], out)
			else:
				out.append([path + [key], new[key]])
	elif old is Array and new is Array and old.size() == new.size() and (old + new).all(func(v): return v is Dictionary):
		for i in new.size():
			diff(old[i], new[i], path + [i], out)
	else:
		out.append([path, new])
	return out


## 把 diff 的变化合到 base 上（改的是 base 本身）
static func apply(base: Dictionary, changes: Array) -> void:
	for change in changes:
		var path: Array = change[0]
		var at: Variant = base
		for key in path.slice(0, -1):
			at = at[key]
		at[path[-1]] = change[1]
