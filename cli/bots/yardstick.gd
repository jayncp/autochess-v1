extends RefCounted
## 量一套阵容多强：和冒险的对手库（data/opponents.json，每套带强度分）打，找出胜率一半的那个分。刻度就是对手库的强度分：
## 差 1 分约是胜率的赔率差 2.7 倍，和打它的人机无关，所以各版人机、各个回合都能放在一起比。对手库最高 6.7 分，再强就量不出来了（封顶 TOP）。

const LOW := -32.0
const WIDTH := 2.0
const BINS := 20
const TOP := LOW + WIDTH * BINS
## 每一格拿几套打
const SAMPLE := 8
## 找到一半的那格之后，上下各几格一起算
const AROUND := 2

var _bins := []
var _known := {}


func _init() -> void:
	var library := RunConfig.load_opponents()
	var groups := range(BINS).map(func(_b): return [])
	for kind in RunConfig.OPPONENT_KINDS:
		var parts := range(BINS).map(func(_b): return [])
		for foe in library[kind]:
			parts[clampi(int((foe.rating - LOW) / WIDTH), 0, BINS - 1)].append(foe)
		# 两类各取一半，在格子里隔开取：固定的，每次都是这几套
		for b in BINS:
			for k in mini(SAMPLE / 2, parts[b].size()):
				groups[b].append(AdventureRun.lineup_of(parts[b][parts[b].size() * k / mini(SAMPLE / 2, parts[b].size())].code))
	_bins = groups


## 强度分；空场是 LOW
func rate(lineup: Array) -> float:
	if lineup.is_empty():
		return LOW
	var key := var_to_str(lineup)
	if not _known.has(key):
		_known[key] = _rate(lineup)
	return _known[key]


func _rate(lineup: Array) -> float:
	var wins := {}
	var low := 0
	var high := BINS
	while low < high:
		var mid := (low + high) / 2
		if _wins(lineup, mid, wins) >= 0.5:
			low = mid + 1
		else:
			high = mid
	# 下面的当全赢、上面的当全输
	var from := maxi(low - AROUND, 0)
	var rating := LOW + WIDTH * from
	for b in range(from, mini(low + AROUND, BINS)):
		rating += WIDTH * _wins(lineup, b, wins)
	return rating


## 和第 b 格的胜率，平局算半场
func _wins(lineup: Array, b: int, known: Dictionary) -> float:
	if not known.has(b):
		var score := 0.0
		for foe in _bins[b]:
			score += {1: 1.0, 2: 0.0, 3: 0.5}[BattleSim.simulate(lineup, foe).winner]
		known[b] = score / _bins[b].size() if _bins[b] else 1.0
	return known[b]
