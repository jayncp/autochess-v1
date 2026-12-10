class_name JsonIO
## JSON 的读写里几处共用的小工具（数据文件、存档、对局记录）。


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
