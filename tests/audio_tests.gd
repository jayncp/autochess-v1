extends RefCounted
## 音效和音乐的逻辑（docs/design/ui.md 第 7 节），不依赖节点的那些：素材齐全（Audio.PEAKS 和文件一一对应，导入的设置），
## cue 算出来的开始时间、节流、音量；SoundRules：备战的操作、战斗的事件和速度各放什么。由 run_tests.gd 调用。

const CARD := "tiger"

var failures: Array[String] = []


func run() -> Array[String]:
	_test_files()
	_test_cue()
	_test_throttle()
	_test_volume()
	_test_run()
	_test_battle()
	print("声音：6 组")
	return failures


func _same(got: Variant, expect: Variant, label: String) -> void:
	if got != expect:
		failures.append("[audio] %s：应是 %s，实际 %s" % [label, expect, got])


## 每个音效都有文件、没有多出来的，不压缩、不循环；两首音乐循环，拍数和设计工作区的清单一样
func _test_files() -> void:
	var files := Array(DirAccess.get_files_at(Audio.SFX_DIR)).filter(func(f): return f.ends_with(".wav")).map(func(f): return f.get_basename())
	var ids := Audio.PEAKS.keys()
	files.sort()
	ids.sort()
	_same(files, ids, "音效的文件")
	for id in ids:
		var stream: AudioStreamWAV = load(Audio.SFX_DIR + id + ".wav")
		_same([stream.format, stream.loop_mode, stream.stereo], [AudioStreamWAV.FORMAT_16_BITS, AudioStreamWAV.LOOP_DISABLED, false], id + " 的导入设置")
		if stream.data != AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(Audio.SFX_DIR + id + ".wav")).data:
			failures.append("[audio] %s 导入的和文件不一样：文件换了没重新导入（修改时间没变时先 touch，再 godot --import）" % id)
		if Audio.PEAKS[id] / 1000.0 >= stream.get_length():
			failures.append("[audio] %s 的落点超出了文件的长度" % id)
	for spec in [["calm", 98.0, 192], ["battle", 120.0, 96]]:
		var music: AudioStreamOggVorbis = load(Audio.MUSIC[spec[0]])
		_same([music.loop, music.loop_offset, music.bpm, music.beat_count, music.bar_beats], [true, 0.0, spec[1], spec[2], 4], spec[0] + " 的导入设置")
		if absf(music.get_length() - spec[2] * 60.0 / spec[1]) > 0.01:
			failures.append("[audio] %s 的长度 %s 和拍数对不上" % [spec[0], music.get_length()])


## 提前落点那么久开始放；来不及就现在放；战斗的速度先除进 until；升调放得快，提前得少
func _test_cue() -> void:
	for spec in [["merge", 0.4, 0, 0.117], ["clash", 0.12, 0, 0.087], ["clash", 0.12 / 2, 0, 0.027], ["clash", 0.12 / 5, 0, 0.0],
			["bless", 0.3 / 2, 0, 0.0], ["click", 0.0, 0, 0.0], ["victory", 0.0, 0, 0.0], ["support", 0.4, 12, 0.3075], ["death", 0.15, 0, 0.044]]:
		var got := Audio.wait_for(spec[0], spec[1], spec[2])
		if absf(got - spec[3]) > 0.0005:
			failures.append("[audio] %s 对在 %s 秒之后（%d 个半音）应等 %s 秒，实际 %s" % [spec[0], spec[1], spec[2], spec[3], got])


## 同一个 0.1 秒里只放一次，不同的互不影响；被挡下的不往后推
func _test_throttle() -> void:
	Audio._last.clear()
	var got := [["rage", 1000], ["rage", 1050], ["rally", 1050], ["rage", 1099], ["rage", 1100], ["rage", 1150]].map(func(x): return Audio._allow(x[0], x[1]))
	_same(got, [true, false, true, false, true, false], "节流")
	Audio._last.clear()


func _test_volume() -> void:
	_same([Audio.volume(0), Audio.volume(50), Audio.volume(100), Audio.volume(120)], [0.0, 0.25, 1.0, 1.0], "滑块到音量")


## 真的操作发生的事放什么：状态是平常的一局，牌直接摆进去
func _test_run() -> void:
	var state := RunState.new(RunConfig.new(7))
	state.start_round()
	state.gold = 100
	var ops := [
		["买", func(): return state.buy(0), ["coin_buy"]],
		["刷新", func(): return state.refresh(), ["refresh"]],
		["锁定", func(): return state.set_locked(true), []],
		["升级", func(): return state.buy_level(), ["upgrade"]],
	]
	for op in ops:
		var out: RunState.Outcome = op[1].call()
		_same([out.reason, SoundRules.run(out.events)], ["", op[2]], op[0])
	while state.hand:
		var out := state.sell([RunState.HAND, 0])
		_same([out.reason, SoundRules.run(out.events)], ["", ["coin_sell"]], "卖")
	state.gain(CARD)
	_same(SoundRules.run(state.drop([RunState.HAND, 0], [RunState.LINEUP, 0]).events), ["drop"], "上场")
	_same(SoundRules.run(state.sort_hand().events), [], "整理手牌")
	# 结算：拿到金币；自动升级时加上升级；没有金币的（只扣生命）不放。自己打开的卡包跟着动画放
	var pack: String = ItemDB.all().keys().filter(func(id): return ItemDB.item(id).kind == "pack")[0]
	for spec in [["结算", [{"type": "result"}, {"type": "gold", "gold": 7}, {"type": "refresh", "source": "auto"}], ["coin_sell"]],
			["结算并升级", [{"type": "result"}, {"type": "income", "gold": 5}, {"type": "level_up"}], ["coin_sell", "upgrade"]],
			["结算没有金币", [{"type": "result"}, {"type": "life", "change": -1}], []],
			["再战", [{"type": "rematch"}, {"type": "gold", "gold": 7}], ["coin_sell"]],
			["开卡包", [{"type": "use", "card": pack}], []],
			["选卡包里的牌", [{"type": "choose", "card": CARD}, {"type": "gain", "card": CARD}], ["drop"]],
			["选事件", [{"type": "choose", "kind": "event"}, {"type": "gold", "gold": 5}], []],
			["没发生什么", [], []]]:
		_same(SoundRules.run(spec[1]), spec[2], spec[0])


func _test_battle() -> void:
	# 速度的三档
	for id in Audio.PEAKS:
		_same([SoundRules.plays(id, 2), SoundRules.plays(id, 1), SoundRules.plays(id, 0)],
			[true, id in ["clash", "assist", "lethal", "death", "shelter_break"], false], id + " 按速度放不放")
	# 对撞：交战加上最要紧的一个
	var none := {"shelter": false, "sturdy": 0}
	var sturdy := {"shelter": false, "sturdy": 2}
	var immune := {"shelter": false, "sturdy": 0, "immune": true}
	var shelter := {"shelter": true, "sturdy": 0, "lethal": true}
	var killed := {"shelter": false, "sturdy": 0, "lethal": true, "killed": true}
	for spec in [[none, none, ["clash"]], [none, sturdy, ["clash", "sturdy"]], [immune, none, ["clash", "sturdy"]],
			[sturdy, shelter, ["clash", "shelter_break"]], [shelter, killed, ["clash", "lethal"]], [killed, killed, ["clash", "lethal"]]]:
		_same(SoundRules.clash([spec[0], spec[1]]), spec[2], "对撞 %s" % [[spec[0], spec[1]]])
	# 多一次升 2 个半音、最多 12；湮灭是腐蚀降 3 个半音
	_same([SoundRules.beat("rally"), SoundRules.beat("rally", 2), SoundRules.beat("support", 9), SoundRules.beat("annihilate"), SoundRules.beat("annihilate", 1)],
		[["rally", 0], ["rally", 4], ["support", 12], ["corrode", -3], ["corrode", -1]], "一拍")
	_same([SoundRules.result(2), SoundRules.result(1), SoundRules.result(3)], [["victory", 0.0], ["defeat", 0.0], ["defeat", -3.0]], "胜负")
	# 倒计时：前四下原样，最后一下升 5 个半音、加 2 dB
	_same([5, 4, 3, 2, 1].map(SoundRules.countdown),
		[["countdown", 0, 0.0], ["countdown", 0, 0.0], ["countdown", 0, 0.0], ["countdown", 0, 0.0], ["countdown", 5, 2.0]], "倒计时")
	# 回放时会放的每个 id 都在表里
	for skill in CardDB.BASE_SKILLS:
		if not Audio.PEAKS.has(SoundRules.beat(skill)[0]):
			failures.append("[audio] %s 没有音效" % skill)
