class_name TrialRun
extends RefCounted
## 冒险（试玩）的一局（docs/plans/shop-build-dev.md 3.3）：玩家的 RunState 和一个临时对手。纯逻辑。
## 页面只通过 player 的操作和查询碰状态；去战斗、回来都是同一个对象（current，场景之间共用）。
## 对手是临时的：另一个 RunState 由机器人（RunBot）运营，牌库各用各的，种子从这一局的种子来。
## 下一步换成对手库时只换 opponent_lineup() 和 next_round() 里对手的那一半。

## 正在进行的这一局；没有为 null
static var current: TrialRun

var player: RunState
var _opponent: RunState
var _bot: RunBot


## 开一局：玩家进入第 1 回合（对手到开战时才运营到同一回合）
static func start(seed_value := randi()) -> TrialRun:
	var run := TrialRun.new()
	run.player = RunState.new(RunConfig.new(seed_value))
	run.player.start_round()
	run._opponent = RunState.new(RunConfig.new(hash([seed_value, "opponent"])))
	run._bot = RunBot.new(run._opponent)
	current = run
	return run


## 开战时对手的阵容（BattleSim 的格式）：机器人先运营到和玩家同一个回合
func opponent_lineup() -> Array:
	while _opponent.turn < player.turn:
		_opponent.start_round()
		_bot.act()
	return _opponent.lineup()


## 打完一场：双方进入下一回合（对手的运营在下次开战时做）。返回玩家这边的"发生了什么"
func next_round() -> RunState.Outcome:
	return player.start_round()
