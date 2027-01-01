# 存档

> 活文档：存档放在哪、有哪些文件、字段、版本和升级规则。以后要存新内容时更新这里。
> 设置页面的布局见 [ui.md](ui.md) 6.7；计划和讨论见 [../plans/archive/settings-save.md](../plans/archive/settings-save.md)。

## 1. 位置

存档目录是 Godot 的 `user://`，项目设置里改成了固定的名字 `magicqueue`（`application/config/use_custom_user_dir`、`custom_user_dir_name`），不跟着项目名变。

| 平台 | 存档位置 |
|---|---|
| Windows | `%APPDATA%\magicqueue\` |
| macOS | `~/Library/Application Support/magicqueue/` |
| Linux | `~/.local/share/magicqueue/` |
| Android | 应用内部存储（`/data/data/<包名>/files/`），玩家看不到，卸载时一起删除 |

- 不支持修改位置。设置页面显示路径，PC 上可以复制、打开文件夹。
- 从编辑器运行（`just run`）用的也是这个目录，本机试玩的记录就是正式记录。
- 同一个目录里还有引擎自己的 `logs/`、着色器缓存这类，和存档无关。
- **Android 包名**：定为 `com.jayncp.magicqueue`（导出预设里已经是它）。之后再改就等于换了一个应用，存档会丢。0.x 版本用调试密钥打包：覆盖安装要求每次是同一个密钥，这台机器上的调试密钥文件要备份一份，换了密钥只能卸载重装，存档跟着丢。

## 2. 文件

| 文件 | 内容 | 代码 |
|---|---|---|
| `settings.cfg` | 设置 | `GameSettings`（`scripts/core/game_settings.gd`） |
| `save.json` | 进度 | `SaveData`（`scripts/core/save_data.gd`） |
| `run.json` | 冒险模式正在打的一局 | `RunSave`（`scripts/core/run_save.gd`） |
| `versus.json` | 多人正在打的一局（只有房主那边有） | `VersusSave`（`scripts/core/versus_save.gd`） |
| `versus_mismatch/` | 多人里预演和房主对不上时两边的状态（只有开发模式写，查问题用，可以删） | `VersusClient`（`scripts/core/versus_client.gd`） |
| `records/adventure/` | 冒险模式的对局记录（第 5 节） | `RunRecord`（`scripts/core/run_record.gd`） |
| `records/versus/` | 多人的对局记录（第 5 节最后"多人的记录"），只有房主那边有 | `VersusRecord`（`scripts/core/versus_record.gd`） |

都是静态类（对局记录的一局是一个对象，读写文件的是静态函数）。设置和进度启动时（场景管理器）读一次，改了立刻写；`run.json` 在每个存档点写，进冒险时读。文件路径是静态变量，测试和截图的文件放在带进程号的临时目录里（`test_<进程号>/`、`capture_<进程号>/`），跑完删掉：两个进程同时跑不会互相覆盖，也不读写玩家的存档。

### settings.cfg

Godot 的 `ConfigFile`（文本）。缺的项用默认值，不认识的项和不合法的值忽略。

| 节 | 键 | 默认 | 说明 |
|---|---|---|---|
| `battle` | `speed` | `1.0` | 默认速度，0.5、1、2、5、20 之一。每场开战时读；战斗中可以临时切，临时切的不写回 |
| `board` | `compact` | `false` | 紧凑模式（闯关布阵、科研模式、战斗的队列用紧凑卡）。只有这一个值，在设置页面里切，切了立刻写回；从齿轮菜单打开的设置关掉时页面按新的值重新布局 |
| `board` | `split_equip` | `true` | 下场时拆开装备（[ui.md](ui.md) 6.7）：场上带装备的角色拖到手牌、细看的"回手牌"拆不拆。闯关布阵、冒险的备战页面读它；冒险的对局状态不读设置，由页面传给 `RunState.drop`（记进对局记录，重演不看设置）。旧的设置文件没有这一项，当作开 |
| `board` | `collapsed_view` | `"full"` | 冒险、多人的备战页面收起商店后显示什么（[ui.md](ui.md) 6.7、6.8）：`full` 完整对手（没有商店的细栏），`foe` 商店和对手，`cards` 更大的牌（不显示对手）。从齿轮菜单打开的设置关掉时页面按新的值重新布局。没有这一项、不认得的值当作 `full` |
| `audio` | `music`、`sfx` | `60.0`、`80.0` | 音乐、音效的音量，0–100（[ui.md](ui.md) 6.7、第 7 节）。旧的设置文件没有，用默认的 |
| `audio` | `music_on`、`sfx_on` | `true` | 音乐、音效开着没有（静音时音量留着） |
| `dev` | `dev_mode` | `false` | 开发模式（[ui.md](ui.md) 6.7）。设置页面里切，开着时才有调试的入口：冒险的调试控制台、图鉴里改钻石和皮肤，教学关、难度都能选。玩家版的包里没有这个开关、读的时候当作关 |
| `dev` | `new_bots` | `false` | 试玩：多人里由这台设备新开的局，人机用新的打法（`VersusBot`）；开发模式开着才算（`GameSettings.new_bots_on`） |
| `welcome` | `hide` | `false` | 首次打开的对话框选了"不再弹出"（[ui.md](ui.md) 6.1），启动时不再弹。旧的设置文件没有这一项，当作没选过 |
| `update_notes` | `seen` | `""` | 看过的更新公告里最新的一版（`data/update_notes.json` 的版本号，不带 `-alpha`；[ui.md](ui.md) 6.11）。打开更新公告就记下；公告里有比它新的一版时主菜单的按钮带红点。旧的设置文件没有这一项（空的），当作没看过 |
| `player` | `id` | 空 | 多人里这台设备的编号：第一次打开多人的入口时随机生成（32 位十六进制），不显示、不能改，只发给房主；掉线、重开之后靠它认回自己的座位 |
| `player` | `name` | 空 | 多人里的名字，最多 6 个汉字的宽度；第一次是"玩家"加 4 位数字 |
| `player` | `avatar` | 空 | 多人里的头像：角色卡的 id，或者自己有的皮肤的 id；第一次随机一张（不和人机的重）。戴不了的（卡、皮肤没有了）打开入口时换成随机的 |
| `player` | `join_address` | 空 | 加入房间时上次手动填的地址，照玩家填的写法 |
| `online` | `address`、`port` | 空、`46100` | 线上服务（中转服务器）的地址、端口（[ui.md](ui.md) 6.12）。粘贴的加入信息是别的服务器时跟着换成它的（体验码留着不动，`expires` 清成 0，等连上新的服务器再知道） |
| `online` | `code` | 空 | 自己的体验码，写成 `XXXX-XXXX-XXXX`，明文存；只发给 `address` 现在写着的那台服务器（换了地址之后就是发给新的那台）。地址或体验码是空的就是没设置 |
| `online` | `expires` | `0` | 体验码到期的时间（Unix 秒），每次连上服务器时按它说的更新；0 是还不知道（入口的点照样是绿的，只是不写还有几天） |
| `online` | `create_mode`、`join_mode` | `"lan"` | 创建房间、加入房间上次选的：`lan` 局域网、`online` 线上。继续上次的房间照 `create_mode` |

### save.json

```json
{
  "version": 1,
  "levels": {
    "tut_engage": {"cleared": true, "first_cleared": "2026-11-11T16:52:25"}
  },
  "adventure": {
    "easy": {"played": 5, "cleared": 2, "best": 20},
    "medium": {"played": 1, "cleared": 0, "best": 13}
  },
  "diamonds": 17,
  "skins": {"owned": ["phoenix.ink", "tiger.girl"], "using": {"tiger": "tiger.girl"}}
}
```

| 字段 | 说明 |
|---|---|
| `version` | 存档格式的版本，现在是 1 |
| `levels` | 闯关记录：关卡 id → 记录。没有记录的关卡不出现；认不得的 id（拿掉了的关卡，比如原来的猪突猛进、虎虎生风）读的时候丢掉，下次写的时候就没有了 |
| `levels.<id>.cleared` | 已通关。只有我方胜才算，平局、失败不算；科研模式的战斗不记。清除闯关记录时去掉 |
| `levels.<id>.first_cleared` | 第一次通关的本地时间，不显示；再次通关不改，清除闯关记录也留着。没有它就是从没通关过：第一次通关给钻石（[levels.md](levels.md) 第 1 节）和记这个时间一起写一次，有了它就不再给 |
| `adventure` | 冒险每一档难度的战绩：难度 id → 记录。没打过的难度不出现；加这个字段之前的存档没有它，读的时候当空的 |
| `adventure.<id>.played` | 开了几局：开新的一局时加一（中途放弃的也算；从对局记录接出来的一局不算） |
| `adventure.<id>.cleared` | 通关几次 |
| `adventure.<id>.best` | 最远到第几回合：每进入一个回合时更新（从对局记录接出来的一局不更新） |
| `diamonds` | 有几个钻石（局外货币，[adventure.md](adventure.md) 第 11.1 节）。冒险的一局结束时（出局、通关、止步）加上这一局挣到的（从对局记录接出来的一局不加），关卡第一次通关时加上这一关的，买皮肤时扣；加这个字段之前的存档没有它，读的时候当 0 |
| `skins` | 皮肤（[adventure.md](adventure.md) 第 11.2 节）；加这个字段之前的存档没有它，读的时候当空的 |
| `skins.owned` | 有的皮肤（皮肤的 id，按拿到的先后）。买了、按条件发了时加；买皮肤扣钻石和记下这张一起写一次 |
| `skins.using` | 每张卡用着的皮肤：原卡的 id → 皮肤的 id；用原版的卡不出现。认不得的、不是这张卡的、没有的皮肤读的时候当原版 |

- 关卡选择里已通关的关卡显示绿框和右上角的绿色对号。教学关按顺序解锁，不另存开关：看上一关的 `cleared`（[levels.md](levels.md) 第 1 节）。
- 设置页面的"清除闯关记录"去掉每一关的 `cleared`（教学关又从第一关打起），留着 `first_cleared`（再通关不再给钻石），不动设置、冒险的战绩、钻石和皮肤。
- 冒险的难度解锁不另存开关，看上一档的 `cleared`（[adventure.md](adventure.md) 第 8 节）；选难度的那一层写这一档的战绩。只有写存档的一局记战绩、加钻石（游戏里开的局；测试、机器人的统计、`just run-build` 不记），开发模式下打的局、用了调试操作的局照常记；从对局记录接出来的一局（`run.json` 的 `run.from` 不空）不记战绩（开了几局、最远的回合、通关）、不加钻石，也就不算第一次通关（不送皮肤、不解锁下一档难度）。
- 按条件得的皮肤（某一档第一次通关、教学关全部通关）不另存"发过没有"：启动时（读完进度存档）、一局结束时、关卡通关时按 `adventure` 的通关次数和 `levels` 的通关记录补一遍（`SkinDB.grant`），先通关、后有皮肤的也拿得到。

### run.json

冒险模式正在打的一局（规则见 [adventure.md](adventure.md) 第 9 节）。和进度分开，**只有一份**：

- 存档点：进入回合、选定天赋、选定事件、事件办完或放弃（停下也算办完）、选定对手。选定天赋、事件这类玩家的操作在 `AdventureRun.SAVE_OPS` 里（`choose_talent`、`choose_event`、`event_step`、`skip_event`），做成之后由 `is_save_point` 判断这一刻是不是存档点：还没选定对手，事件也没有办到一半（办了一步、还没办完：变化、熔炼做了一次还没停）。每个存档点整份覆盖。存的是做成之后的状态，连同这之前的买卖、摆阵、用掉的效果牌；删天赋、办到一半的那一步不存。魔鬼交易选定就成交并存档，退出重进救不回来。有天赋、事件没处理完时不能选对手，所以这些存档点总在选定对手之前；选定对手之后不再存，开战也不存档，所以战斗中途退出、"重来"读到的都是选定对手那一刻。两种重来（调整阵容、重来这回合）之后再写一次，只改用掉的次数 `run.retries_used`：存的还是选定对手那一刻，退出再进来不回满。最后一个回合再战之后也写一次：回到选定对手那一刻，扣了 1 点生命、给了 7 金币、次数清零，之后重来、读档都回到这里（读回之后补上这几样的是 `AdventureRun._reload`）。
- 随机的结果不另外存档：用效果牌（进化、重铸、置换、呼朋引伴、见机行事）、开卡包之后退出再进来，回到最近的存档点，换一个操作顺序会得到不一样的随机结果，允许。
- 一局结束（出局、通关、止步）时删掉。这一局的对局记录另存（第 5 节）。

```json
{
  "version": 5,
  "battle_version": 15,
  "run": {
    "seed": "123", "difficulty": "easy",
    "player": {"version": 8, "turn": 5, "gold": 14, "life": 5, "max_life": 5, "pending_talents": [], "pending_cards": [],
      "pending_events": [{"offer": ["supply", "copy"], "event": "", "steps": 0}], "event_log": [], "next_event": "", "next_talent": "", "hand": [...], ...},
    "foes": [{"code": "soldier / angel", "rating": -22.15, "kind": "built", "tier": "weak", "pack": "star_1", "gold": 0, "view": "all"}, {...}],
    "picked": -1, "results": ["win", "loss"], "used": ["..."],
    "rng": {"seed": "...", "state": "..."}, "event_rng": {"seed": "...", "state": "..."},
    "diamonds": {"progress": 2, "strong": 1, "clear": 0}, "retries_used": 0
  }
}
```

| 字段 | 说明 |
|---|---|
| `version` | 文件格式的版本，现在是 5（2：去掉"第几次打这个对手"；3：对手带看法 `view`；4：挣到的钻石 `diamonds`；5：对手是哪一种合成一项 `tier`、两个对手同一个卡包，`retries_used` 一定有） |
| `battle_version` | 写的时候的 `BattleSim.VERSION`：战斗规则变了，对手库的强度不再作数 |
| `run.seed`、`run.difficulty` | 种子（字符串）和难度；读的时候按难度现读回合表、对手库、天赋和事件（`data/adventure.json`、`data/opponents.json`、`data/talents.json`、`data/events.json`）和经济规则（`data/economy.json`），三次天赋的品质顺序按种子重新抽（和开局时一样） |
| `run.player` | 玩家的对局状态 `RunStateCodec.to_dict(玩家)`，字段见下 |
| `run.foes` | 这个回合的两个对手（弱的在前）：`code` 阵容码（英文 id）、`rating` 强度分、`kind` 哪一类（`meta` 均衡的、`built` 凑出来的）、`tier` 哪一种（`weak` 弱、`strong` 强、`elite` 精英、`boss` 首领：`AdventureRun.foe_kind`）、`pack` 这一回合的卡包（两个对手是同一个；给不给看 `AdventureRun.payout`）、`gold` 强的赢了另给的金币（别的是 0）、`view` 玩家看得到多少（`all` 全部、`half` 前一半、`equip` 装备未知、`order` 顺序未知；顺序未知的另有 `order`：打乱的顺序，第 k 个位置摆阵容里的第 `order[k]` 个）；精英的回合只有一个，`pack` 是 `""`、`gold` 是 0，`elite` 是办了的精英事件的 id；最后一个回合只有一个首领，`pack` 是 `""`、`gold` 是 0 |
| `run.picked` | 选定了第几个，没选是 -1 |
| `run.results` | 打过的每个回合的结果：`win`、`draw`、`loss` |
| `run.used` | 这一局出现过的对手的阵容码（不再抽到） |
| `run.rng` | 对手和卡包的抽取用的随机数（种子和状态都是字符串，64 位整数经过 JSON 会丢精度） |
| `run.event_rng` | 事件的抽取用的随机数（同上），不占对手的 |
| `run.from` | 从对局记录接出来的一局（"从这里开始""接着打"）：`{file: 原记录的文件名, turn: 第几回合}`，同对局记录文件头的 `from`；不是接出来的一局没有这个字段（旧的存档也没有，当作不是）。有它的一局不给局外的奖励（`save.json` 的战绩、钻石）。对局记录里回合开始时的状态 `start` 是同一份，所以接出来的局的记录里也带着；从这样的记录再接，换成指向新的这一份 |
| `run.retries_used` | 这个回合重来了几次（调整阵容、重来这回合各算一次；上限是难度的 `retries`，简单不限，`data/README.md`），进入新的回合、再战清零。重来读回去的那一刻里是那时的数，不跟着退回去：重来之后照新的数再写一次存档 |
| `run.diamonds` | 这一局到这个存档点挣到的钻石：`progress` 进度（活着过了给钻石的回合）、`strong` 打赢强对手和精英、`clear` 通关（[adventure.md](adventure.md) 第 11.1 节）。每次结算时加，一局结束时合计加进 `save.json` 的 `diamonds`；跟着存档点走，重来、读档不会多算 |

`run.player` 的字段（`RunState.VERSION` 现在是 8）：

| 字段 | 说明 |
|---|---|
| `version` | `RunState.VERSION` |
| `turn`、`gold`、`xp`、`level` | 回合、金币、经验、等级 |
| `debt` | 这个回合是不是负债（回合开始时发完钱金币还小于 0） |
| `pool` | 牌库（每种牌剩几张，含随机数） |
| `shop`、`locked`、`free_refreshes` | 商店的牌、锁没锁、免费刷新的次数 |
| `hand`、`lineup` | 手牌（含效果牌）、队列，一张牌是一项（见下） |
| `life`、`max_life` | 生命和上限 |
| `pending_talents` | 待选的天赋，排队，先来的先选：`{stage, quality, slots}`，摆出来的 6 张，每个位置明的和盖着的 |
| `pending_cards` | 待选的牌，后来的在后面、先选（四种，见下） |
| `pending_events` | 待处理的事件，排队：`{offer: 摆出的两个, event: 选了哪个, steps: 办了几步}` |
| `event_log` | 处理过的事件 `{event, turn, steps, end}`，`end` 是 `done` 办过、`skip` 放弃 |
| `next_event`、`next_talent` | 调试控制台指定的下一个事件、下一次天赋（下一次摆天赋时第一张是它） |
| `talents` | 拿到的天赋，按拿到的先后（见下） |
| `talent_pool` | 天赋池（含随机数、删掉的） |
| `talent_order` | 三次天赋的品质（改过的） |
| `rng` | 玩家的随机数 |

**一张牌**：角色是 `{card, tags, equip}`，`equip` 是装着的装备，自己也是一项 `{card, tags}`，没带是 `{}`；单独的装备、效果牌是 `{card, tags}`。`tags` 是跟着这张牌走的加成的标签（[adventure.md](adventure.md) 第 6 节）。成长装备是衍生卡 `growth_gear_1`、`growth_gear_2`，每回合加的战斗力是带着它的角色身上一条普通的战斗力标签，来源是这件装备。

**待选的牌**（`pending_cards` 的一项）：`{kind, source, cards}`，`source` 是它从哪来，`cards` 是摆出来的几张：

| `kind` | 是什么 | `source` 和别的键 |
|---|---|---|
| `pack` | 打开了的卡包摆出来的几张 | 卡包 |
| `pick` | 天赋给的"从几张里选 1 张" | 天赋；`gain` 拿几张 |
| `swap` | 置换、事件"变化"摆出来的几张 | 效果牌或事件的 id；被换的那一项身上带着 `swapping: true`（角色身上的装备也可以） |
| `event` | 事件"熔炼"摆出来的几张 | 事件 |

**拿到的天赋**（`talents` 的一项）：`{id, turn, stage, source, counts, fired, kept, stored}`：拿到的回合、第几次天赋、来源，每条效果遇到几次（`counts`，"每几次"按它数）、触发了几次（`fired`，次数上限按它数），记住的牌（`kept`）、存入的金币（`stored`）。来源 `source` 是 `{kind, id}`：`talent`（别的天赋给的，`id` 是那条天赋）、`event`（事件给的，`id` 是那个事件）、`debug`（调试控制台拿的，`id` 是空的），以后加新来源只加 `kind`；自己选的是 `{}`、占天赋的座，有来源的是额外的天赋。

**不存的**：天赋一直生效的（改数的条目、金币的下限、这个回合不能做的操作、全队的加成）读的时候按 `data/talents.json` 现算；全队的加成给哪些牌按场上的阵容现算，不在牌上（"每回合永久 +1"这种存在牌上的标签除外）。

**不能重抽**：牌库、玩家、天赋池、对手、事件五个随机数的状态都在存档里；两个对手和卡包、天赋的 6 张、事件的两个在进入回合时就抽好（天赋要在选对手之前选，重来改不了）；卡包打开时才抽，重进之后按同样的顺序操作，开出来的一样。

**读的时候**（`RunSave.check()`）：

| 情况 | 结果 |
|---|---|
| 没有存档 | `none` |
| 读不了、缺字段（先试 `.bak`） | `broken` |
| `version` 比游戏新，或 `run.player.version` 比 `RunState.VERSION` 新 | `newer` |
| `version` 比游戏旧，或 `run.player.version` 比 `RunState.VERSION` 旧 | `old` |
| `battle_version` 和现在的不一样 | `rules` |
| 这一局里有认不得的卡、天赋、效果牌或难度（`AdventureRun.unknown`） | `old` |

后四种这一局不能继续，界面提示原因，开新的一局时 `RunSave.clear()` 删掉。写法和 `save.json` 一样（先写 `.tmp`、留 `.bak`）。一局的存档不做升级：文件的格式（`RunSave.VERSION`）或 `RunState` 的格式（`RunState.VERSION`）改了，旧的直接作废（`old`）。

**数据用宽松的规则**：卡、天赋、效果牌、对手库、回合表、经济规则的数值变了，存着的一局照样接着打（数值按现在的数据算，经济规则也是读档时现读的）。只有这一局里用到的 id 认不得时作废：牌库、商店、手牌、队列、待选的牌里的卡和效果牌，记住的牌，选了的、待选的、天赋池里的天赋（单人的），待处理的、处理过的事件，两个对手的阵容和卡包（精英的事件），难度，牌上认不得的标签（以后版本的种类）。标签里存的是打上去时的数，调了数值也不变。天赋的效果条数变了时，它的计数（`counts`、`fired`）按现在的条数补 0 或截掉。中途换过数据的一局在对局记录里看得出来（第 5 节）。

### versus.json

多人的一局（规则见 [versus.md](versus.md) 2.9），房主那边只有一份。每个回合开始的事（发钱、刷新商店、摆天赋、定配对）都做完之后、拍卖之前写一次，打完了删掉；回合中间座位换了人，只改 `people` 那一段再写。写法同 `run.json`（先写 `.tmp`、留 `.bak`）。读回来停在这一回合的开头，接着从拍卖或备战走，回合开始的事不再做；真人都先当作掉线。

```json
{
  "version": 1, "state_version": 8, "battle_version": 15,
  "run": {
    "seed": "123", "turn": 6, "talent_order": [3, 1, 3],
    "pool": {"counts": {"tiger": 12, ...}, "removed": {}, "seed": "...", "state": "..."},
    "people": [{"who": "a1b2", "name": "阿明", "avatar": "tiger"}, {"who": "", "name": "星尘", "avatar": "star_mage"}, ...],
    "seats": [{"alive": true, "life": 88, "life_since": [5, 41.25], "streak": -2, "rank": 0, "out_turn": 0,
      "results": [{"turn": 1, "foe": 3, "mirror": false, "result": "win"}, ...], "earned": 96, "lineup": [["tiger", "lionheart", [], []], ...],
      "state": {...}}, ...],
    "history": [{"pairs": [[0, 3], [1, 7], ...], "mirror": []}, ...],
    "rng": {"seed": "...", "state": "..."}
  }
}
```

| 字段 | 说明 |
|---|---|
| `version` | 文件格式的版本（`VersusSave.VERSION`），现在是 1 |
| `state_version`、`battle_version` | 写的时候的 `RunState.VERSION`、`BattleSim.VERSION` |
| `run.seed`、`run.turn` | 种子（字符串）、第几回合；人数是 `seats` 的个数。规则（`data/versus_economy.json`、`data/versus.json`、经济规则、天赋）读的时候现读 |
| `run.talent_order` | 这一局抽到的几次天赋的品质 |
| `run.bots` | 这一局的人机是哪一种：`""` 是 `RunBot`，`"new"` 是新的打法（试玩）；开局时定，重开、重演都照它。以前存的没有，算 `""` |
| `run.pool` | 共用的牌库，只写这一份；读回来所有座位指着同一个 |
| `run.people` | 每个座位是谁：`who` 真人的编号（人机是空的）、`name`、`avatar`（一张卡的 id）；人机代打的另有 `was`：原来的真人 `{who, name, avatar}`，他回来就还给他（以前的存档没有，当作一开始就是人机） |
| `run.seats` | 每个座位：`alive` 活着没有，`life` 生命（出局的可以是负数），`life_since` 什么时候变成这个数的 `[回合, 战斗阶段的第几秒]`（玩家列表的排序、名次用），`streak` 连胜（正）、连败（负），`rank`、`out_turn` 名次和第几回合出局（还没定是 0），`results` 打过的每一回合 `{turn, foe（对手的座位）, mirror（打的是不是他的镜像）, result}`（以前的存档没有，当作空的），`earned` 这一局一共拿到的金币，卖牌、取回存进天赋的本金不算（以前的存档没有，从 0 起），`lineup` 最近一场的阵容，`state` 是 `RunStateCodec` 的那一份（字段同 `run.player`，没有 `pool`） |
| `run.history` | 每回合的配对：`pairs` 哪两个座位打、`mirror` `[打镜像的, 被抄的]`（没有是 `[]`）；最后一项是这一回合的 |
| `run.rng` | 配对、分拍卖剩下的牌、到点替人选用的随机数 |

读的时候（`VersusSave.check()`）的结果和 `run.json` 一样：`none`、`broken`、`newer`、`old`（版本旧，或者有认不得的卡、天赋、效果牌）、`rules`；不升级，不能接着打的作废。

## 3. 写入和读取

- **写入**：先写到 `save.json.tmp`，原来的 `save.json` 改名为 `save.json.bak`，再把 `.tmp` 改名为 `save.json`。写到一半出错，原来的存档还在。
- **读取**：

  | 情况 | 处理 | 主菜单通知 |
  |---|---|---|
  | 没有存档 | 空进度 | 无 |
  | `save.json` 读不了或格式不对 | 改名为 `save.json.broken` 留着，读 `.bak` | "存档读取失败，已用备份恢复。" |
  | 备份也不行 | 从空进度开始 | "存档读取失败，进度已重置。" |
  | 版本比游戏新（旧游戏打开新存档） | 能读的照常读，只读不写 | "存档来自更新版本的游戏，这次的进度不会保存。" |

  "格式不对"指：不是 JSON 对象、没有数字的 `version`（至少 1）、`levels` 不是对象。

## 4. 加新内容

1. 能加字段就加字段，旧存档缺这个字段时用默认值，不用升版本。
2. 改了已有字段的含义或结构时 `VERSION` 加 1，在 `SaveData.load()` 里按版本号逐级升级旧存档（1 → 2 → 3），下次保存时写成新版本。现在只有版本 1，还没有升级代码。`run.json`、`versus.json` 不升级：`RunSave.VERSION`（`VersusSave.VERSION`） 或 `RunState.VERSION` 加 1 之后，旧格式的一局直接作废（`old`，见上面）。
3. 更新本文档的字段表，测试里加旧版本升级的用例。

## 5. 对局记录

冒险模式每打一局自动存一个记录（规则见 [adventure.md](adventure.md) 第 10 节，代码 `RunRecord`）：调难度时看每回合的节奏，玩家回看、重看战斗，发给别人，以后的回放和训练 AI。文件里不带玩家和设备的名字。多人的是另一种格式，见本节最后"多人的记录"；文件的规矩（起名、清理、留着、压缩读写）两种共用 `RecordFiles`。

### 位置

存档目录下的 `records/adventure/`：

- **正在打的一局**：`current.json`（JSON，不压缩），`run.json` 写的时候它也写（进入回合、选定天赋、选定事件、事件办完或放弃、选定对手、两种重来、再战），另外开战时写一次（`run.json` 开战不写），先写 `.tmp` 再改名。退出再进来接着记，先记一笔 `resume`（读回最近的存档点）。读档时 `current.json` 不是这一局的（没有、种子或难度不同、回合对不上），就把它记成放弃，从这里重新记：读回来的是回合开始就从这一回合记起，已经选了对手就从下一回合记起。
- **打完的一局**（出局、通关、止步）：写成 `<结束的时间>-<结果>.json.gz`（如 `20261210-2135-clear.json.gz`，gzip 压缩的 JSON；同一分钟已经有记录时，不管结果，接着加 `-2`、`-3`，列表按时间和这个数排，新的在前），删掉 `current.json`。
- **没打完就开了新的一局**：`current.json` 写成 `<时间>-abandon.json.gz`。从对局记录接着打（"从这里开始""接着打"）时正在打的那一局也这样记成放弃。从对局记录接出来的一局一步都没做（`current.json` 里除了读档 `resume` 没有别的操作；"接着打"重做的几步算做过事）就放弃的，不写文件，直接删掉 `current.json`（`RunRecord.untouched`）。
- **构造出来的一局**（`just run-build`）：直接写成正式文件，文件名一开始就带 `-keep`（"留着"，不算在最近 100 局里，不会因为它删掉别的记录），不动 `current.json`；没打完的结果是 `abandon`。
- 留最近 100 局（按文件名，前面是结束的时间），更早的自动删；标记了"留着"的文件名结尾加 `-keep`（如 `20261210-2135-clear-keep.json.gz`），不删，也不算在这 100 局里。标记和取消就是改名，清理只看文件名，不读文件。一局压缩后约 8 KB。一个回合都没记到的不写。
- 别人的文件放进这个文件夹就是一局记录（按文件名排；比最近 100 局都早的、没标"留着"的，下一局结束时会被删掉）。

### 格式

```json
{
  "header": {
    "format": 9, "game_version": "0.3.1", "battle_version": 15, "state_version": 8,
    "content": [{"name": "base", "version": "0.2.0", "fingerprint": "31c57d96f3604fdc"}],
    "mode": "adventure", "started": "2026-12-10T21:02:11", "ended": "2026-12-10T21:35:40",
    "seed": "123", "difficulty": "easy", "end": "clear", "platform": "pc", "debug": false, "from": {}, "built": ""
  },
  "rounds": [
    {
      "turn": 1, "fingerprint": "31c57d96f3604fdc",
      "foes": [{"code": "soldier / tiger", "rating": -23.5, "kind": "built", "tier": "weak", "pack": "star_1", "gold": 0, "view": "all"}, {"...": "..."}],
      "picked": 0, "result": "win", "debug": false,
      "at_start": {"gold": 4, "level": 1, "xp": 0, "life": 5}, "at_battle": {"gold": 0, "level": 1, "xp": 0, "life": 5}, "at_end": {},
      "lineup": [{"card": "tiger", "equip": "", "tags": [{"kind": "strength", "amount": 5, "source": "t139"}], "equip_tags": []}, {"...": "..."}], "talents": [], "packs": [{"item": "star_2", "card": "porcupine"}],
      "event": {"offer": [], "event": "", "end": "", "steps": 0},
      "start": {"seed": "123", "difficulty": "easy", "player": {"...": "..."}, "foes": ["..."], "picked": -1, "results": [], "used": [], "rng": {}, "diamonds": {}, "retries_used": 0},
      "ops": [
        {"op": "buy", "args": [1], "card": "tiger"},
        {"op": "drop", "args": [["hand", 0], ["lineup", 0]], "card": "tiger"},
        {"op": "pick_opponent", "args": [0]}, {"op": "battle", "args": []}, {"op": "settle", "args": []}
      ],
      "battles": [{"foe": 0, "enemy": [{"card": "soldier", "equip": "", "tags": [], "equip_tags": []}], "mine": [{"...": "..."}], "result": "win", "fortune": 0}]
    }
  ]
}
```

文件头 `header`：

| 字段 | 说明 |
|---|---|
| `format` | 记录格式的版本，现在是 9（9：对手是哪一种合成一项 `tier`、两个对手同一个卡包；回合不再存重打的次数，从操作里数；打完的一局最后一个回合带 `at_end`）。只读这个格式的记录，别的格式的见下面"版本" |
| `game_version` | 开始记的时候游戏的版本（项目设置里的 `application/config/version`） |
| `battle_version`、`state_version` | `BattleSim.VERSION`、`RunState.VERSION`。一局中途不会变（变了 `run.json` 读不了） |
| `content` | 内容来源，一项一个：名字、版本、数据的指纹。现在只有 `base`（游戏自带的数据）；以后有模组就多几项 |
| `mode` | 现在只有 `adventure` |
| `started`、`ended` | 开始记、结束（或放弃）的本地时间；正在打的 `ended` 是 `""` |
| `seed`、`difficulty` | 种子（字符串）、难度，同 `run.json` |
| `end` | 怎么结束的：`out` 出局、`clear` 通关、`stop` 止步、`abandon` 没打完就放弃；正在打的是 `""` |
| `platform` | `mobile` 或 `pc` |
| `debug` | 用没用过调试入口（调试控制台的每一项、代打；构造出来的一局、从对局记录接出来的一局一定是 `true`） |
| `from` | 从对局记录接出来的一局（"从这里开始""接着打"）：`{file: 原记录的文件名, turn: 第几回合}`，只是来源的说明，原记录删了不影响；从接出来的再接，指向上一份。不是接出来的是 `{}` |
| `built` | 构造出来的一局（`just run-build`）：脚本里起的名字；不是是 `""` |

每个回合 `rounds[]`（从开始记的那个回合起，一个回合一项）：

| 字段 | 说明 |
|---|---|
| `turn` | 第几回合 |
| `fingerprint` | 这个回合开始时的数据指纹 |
| `foes` | 两个对手，同 `run.json` 的 `foes`（阵容码、强度分、哪一类、哪一种、这一回合的卡包、强的金币；精英的回合、最后一个回合（首领）只有一个） |
| `picked` | 选了哪个，没选是 -1 |
| `result` | 结算了的结果 `win`、`draw`、`loss`，没结算是 `""` |
| `debug` | 结果是调试的赢、输这一回合（不开战，`battles` 里没有这一场）：对局记录的页面上这一行有调试的标记、没有"看战斗" |
| `at_start`、`at_battle` | 回合开始、最后一次开战时的金币、等级、经验、生命（没开战是 `{}`） |
| `at_end` | 打完的一局（出局、通关、止步）的最后一个回合：结算之后的金币、等级、经验、生命，重演核对它；别的回合是 `{}`（下一回合的 `at_start`、`start` 就是） |
| `lineup` | 最后一次开战时我方的阵容：每个单位一项 `{card, equip, tags, equip_tags}`（没带装备是 `""`；`tags` 是开战时角色身上的全部标签：牌自己的和全队的加成现算的，`equip_tags` 是装备的） |
| `talents` | 这个回合拿到的天赋（含额外的天赋：别的天赋给的、事件给的） |
| `packs` | 这个回合开的卡包和选的牌 `{item, card}`（被重来退回去的不算；置换、事件摆出来的不算） |
| `event` | 这个回合的特殊事件：`offer` 摆出的两个（没有事件是 `[]`）、`event` 选了哪个、`end` 怎么结束的（`done` 办过、`skip` 放弃，还没处理完是 `""`）、`steps` 办了几步 |
| `start` | 这个回合开始时的完整状态（`AdventureRun.to_dict()`，同 `run.json` 的 `run`；回合开始时 `retries_used` 总是 0） |
| `ops` | 这个回合做成了的每一步操作，按先后（见下） |
| `battles` | 每次开战：选的第几个对手、双方的阵容（`enemy` 对手、`mine` 我方，单位同 `lineup`）、结果、财富的金币。战斗的过程不存，按阵容和标签重算（看战斗、重演） |

**操作** `ops[]`：`op` 是方法名，`args` 是调用时的参数原样（位置是 `[区域, 下标]`，区域是 `hand`、`lineup`、`shop`）；操作针对的牌或天赋另记 id：`card`（买、卖、摆的牌（卖掉的可以是效果牌，得 0 金币），用掉的效果牌，选的牌）、`source`（选的牌从哪来：卡包、天赋、置换的效果牌或事件）、`talent`（选的、删的天赋）、`event`（选的、办的、放弃的事件）。做成之后是存档点的那一笔带 `save: true`（`AdventureRun.is_save_point`：选定天赋、选定事件、事件办完或放弃）。没做成的操作不记。

| 种类 | 操作 |
|---|---|
| 备战（`RunState.PLAYER_OPS`） | `refresh`、`set_locked`、`buy`、`buy_level`、`sell`、`drop`（摆阵的每种拖放；场上的角色回手牌不拆装备时多一个参数 `false`，拆的时候没有这一项，同以前的写法）、`insert`（插到两张牌中间：从哪、插到第几个卡位前面；商店、待选的牌先买、先选再插，记的牌同 `buy`、`choose_card`）、`split`、`unequip`、`sort_hand`、`use`（对着一张牌用的效果牌多一个目标的位置：`[区域, 下标]`，角色身上的装备是 `[区域, 下标, "equip"]`）、`choose_card`、`discard_talent`、`choose_talent`、`choose_event`（两个里选一个）、`event_step`（办一步：选项、目标的位置）、`skip_event`（放弃或停下）；调试控制台的 `debug_gold`（加金币）、`debug_life`（加生命）、`debug_card`（拿一张牌）、`debug_item`（拿一张效果牌）、`debug_event`（指定下一个事件）、`debug_talent`（给一条天赋）、`debug_next_talent`（指定下一次天赋） |
| 流程（`AdventureRun.FLOW_OPS`） | `pick_opponent`、`battle`、`rewind`（调整阵容）、`retry`（重来这回合）、`rematch`（最后一个回合的再战：回到选定对手那一刻，扣 1 点生命、给 7 金币、次数回满）、`settle`（结算，之后是下一个回合）；调试的 `debug_win`、`debug_lose`（赢、输这一回合：不开战，之后同结算；没选对手时前面先记一笔 `pick_opponent`）、`debug_bot`（代打的标记，参数是打到第几回合；自己不做事，之后机器人做的每一步照常记） |
| 读档 | `resume`：退出再进来，读回最近的存档点（回合开始、带 `save` 的那一笔或选定对手那一刻；之后的操作不算数，`RunRecord.effective`）；另记当时的数据指纹 `fingerprint` |

重来、读档也是一步操作，之后的接着往下记：文件里是玩家真实做过的全部事情。一个回合重打了几次（调整阵容、重来这回合、再战）从操作里数（`RunRecord.redos`；读档退不回这几样，每一笔都算），不另存。"接着打"把这个回合的操作照原样重做（只去掉最后那一笔开战，`RunRecord.redo_ops`），重做的每一笔记进新的记录。加一种操作、给已有的操作加一个可以不给的参数（不给时和原来一样，如 `drop` 的 `false`）不改记录格式：重演按名字和参数调同一个方法，旧的记录照样重演；旧版本的游戏重演到新的操作时报"不认得的操作"。

### 版本

| 版本 | 什么时候变 | 谁来改 |
|---|---|---|
| 游戏版本（`game_version`） | 每个阶段性成果加中间一位，中间的试玩包加最后一位 | 手动，项目设置里；设置页面最下面显示 |
| 记录格式（`format`） | 文件的结构变了；只读当前格式的记录 | 手动（`RunRecord.FORMAT`） |
| 战斗规则、对局状态 | 已有的规则（`BattleSim.VERSION`、`RunState.VERSION`） | 手动 |
| 数据的指纹（`fingerprint`） | 九个数据文件任何一个的内容变了：`cards`、`awakened`、`derived`、`talents`、`items`、`events`、`economy`、`adventure`、`opponents`。文字、卡图、界面不算。多人进房间核对的是另一个（`GameVersion.versus_fingerprint()`）：再加 `versus_economy`、`versus`，不影响冒险的 | 自动：SHA-256 的前 16 位十六进制，第一次用到时算一次（`GameVersion.fingerprint()`） |

- **只读当前格式**（`RunRecord.read`）：记录格式和现在的 `RunRecord.FORMAT` 不一样的（来自旧版本或更新版本）读不出来，不做升级、不认旧的写法。对局记录的列表里这样的文件只写一行（结束的时间和"来自旧版本"），不能点开，可以删除；`just run-record` 打印它是第几个格式。正在打的一局（`current.json`）是别的格式时，开新的一局照样把它写成放弃的文件（列表里也是这样一行）。
- **能不能重演**（`RunRecord.replayable`）：战斗规则、对局状态的版本和现在的游戏一样，内容来源只有 `base`，每个回合（和每次读档）的数据指纹都和现在的一样。不一样时概况和每回合的内容照样能看，只是不能重演。
- **能不能重看一个回合的战斗**（`RunRecord.watchable`，对局记录的页面的"看战斗"）：按记录里最后一次开战的双方阵容和标签重算，只要战斗规则的版本一样、双方的卡和标签现在都认得就能看；数据的指纹不看。重算出来的结果或财富和记录里的不一样（`RunRecord.same_fight`，数值变了）时提示"数据变了，这场战斗和当时不一样"，不播。
- **中途换过数据**（`RunRecord.fingerprints` 不止一个）：回合开始、读档时的指纹不止一种（数据变了之后接着打的一局），不能重演，分析难度时单独放。
- **从记录接着打**（`RunRecord.can_continue`，玩家版也有）：同读档的规则（这个回合的 `start` 里对局状态的版本、战斗规则的版本一样，没有认不得的东西），读那个回合的 `start`；"接着打"从 `start` 把那个回合的操作（`RunRecord.redo_ops`：开战、两种重来、再战、读档都在里面，只去掉最后那一笔开战）照原样重做一遍，做不下去时停在回合开始；用掉的重来次数、再战扣的生命和给的金币都是重做出来的，一步一步记进新的记录。
- **重演**（`RunRecord.replay`，命令 `just run-record <文件>`）：从记录的第一个回合打起，每一步照原样调同一个操作（`resume` 和读档一样读回最近的存档点），每回合核对开始时的状态、每次开战核对双方的阵容、结果和财富，最后核对怎么结束的和结算之后的状态（`at_end`）；对不上就停下来报是第几回合。

### 多人的记录

多人的一局，房主那边自动存一个（代码 `VersusRecord`，做法见 [versus.md](versus.md) 3.6），客户端不存。目录是 `records/versus/`，和冒险的分开；`current.json`、起名、留最近 100 局、`-keep`、别人的文件放进来就是一局记录，都和冒险的一样。不同的：

- **什么时候写**：每个回合开始、谁坐哪变了（同 `versus.json`），另外开战时。房主退出再"继续上次的房间"接着同一份记，先记一笔 `resume`；`current.json` 不是这一局的（没有、种子、人数或回合对不上）就把它记成没打完，从这一回合重新记。
- **结果**两种：`over` 打完了；`abandon` 没打完：房主开了新的一局，或者存档接不上了（没有、坏了、版本变了，打开多人的入口时查）。
- **不记编号**：真人的编号换成这份记录里的代号 `p1`、`p2`……（按第一次坐下的先后，人机是 `""`）；密码、地址也不记。名字和头像是记的。
- 一局压缩后约 80 KB（8 人、20 回合上下；解开约 750 KB）。列表和名次表只读文件头（`RecordFiles.read_header`）。

```json
{
  "header": {
    "format": 1, "mode": "versus", "game_version": "0.4.0", "battle_version": 15, "state_version": 8, "fingerprint": "e6a5764eeb7e90ea", "protocol": 5,
    "platform": "pc", "seed": "123", "players": 8, "people": 2, "started": "2026-12-30T21:02:11", "ended": "2026-12-30T21:35:40", "end": "over", "turn": 19, "mine": [0],
    "seats": [{"who": "p1", "name": "小满", "avatar": "star_mage", "life": -4, "rank": 3, "out_turn": 17, "level": 6, "talents": ["t053", "t046", "t112"],
      "earned": 246, "value": 52, "tally": {"win": 9, "loss": 7, "draw": 1}, "lineup": [{"card": "tiger", "equip": "", "tags": [], "equip_tags": []}]}, {"...": "..."}]
  },
  "rounds": [
    {
      "turn": 5, "fingerprint": "e6a5764eeb7e90ea", "pairing": {"pairs": [[0, 1], [2, 5], [3, 4]], "mirror": [6, 0]},
      "start": {"seed": "123", "turn": 5, "talent_order": [1, 2, 3], "pool": {}, "people": [{"who": "p1", "name": "小满", "avatar": "star_mage"}], "seats": ["..."], "history": ["..."], "rng": {}},
      "ops": [
        {"seat": 0, "op": "bid", "args": [2, 0]},
        {"seat": 0, "op": "auction_award", "args": [2, 0], "card": "tiger_man", "random": false, "auto": true},
        {"seat": 1, "op": "drop", "args": [["shop", 0], ["lineup", 0]], "card": "tiger"}
      ],
      "lineups": [[{"card": "tiger", "equip": "", "tags": [], "equip_tags": []}], ["..."]],
      "fights": [{"a": 0, "b": 1, "mirror": false, "result": "win", "losses": [0, 9], "ends": 37.25}],
      "after": [{"life": 88, "gold": 12, "streak": 2, "rank": 0}, {"...": "..."}],
      "outs": [{"seat": 7, "rank": 8}]
    }
  ]
}
```

| 文件头 | 说明 |
|---|---|
| `format` | 多人记录的格式（`VersusRecord.FORMAT`），现在是 1，和冒险的各算各的；只读当前格式的 |
| `game_version`、`battle_version`、`state_version`、`fingerprint`、`protocol` | 开始记的时候的游戏版本、战斗规则、对局状态、数据的指纹（多人的那个）、联机协议 |
| `players`、`people` | 几人场、一共几个真人坐过（中途接管的也算） |
| `end`、`turn` | `over`、`abandon`，正在打的是 `""`；打到第几回合 |
| `mine` | 哪几个座位是房主自己的（出局后又接管了别的座位的有两个，一直在观战是 `[]`） |
| `seats` | 每个座位最后是谁（人机代打时 `was` 是原来的人）、生命、名次（没定是 0）、第几回合出局、`level` 等级、`talents` 天赋、`earned` 一共拿到的金币（同 `versus.json`）、`value` 最后的阵容值多少金币（原价，觉醒的按三张）、`tally` 几胜几负几平（镜像的一场只算打镜像的那一方）、最后的阵容；出局的是出局时的，没打完的是当时的 |

| 回合 | 说明 |
|---|---|
| `pairing` | 配对，同 `versus.json` 的 `history` 的一项：`mirror` 是 [打镜像的, 被抄的] |
| `start` | 回合开始的事做完时的完整状态，同 `versus.json` 的 `run`，编号换成代号 |
| `ops` | 按先后的每一步：`seat`（没有座位的是 -1）、`op`、`args`，牌和天赋的 id 同冒险的；`auto` 是到点替人选的、拍卖分的。操作是 `VersusRun.OPS` 里的，加上 `auction_award`（第几张、付了多少，`random` 是没领先随机分到的）、`take_over`、`to_bot`（`name` 是人机的名字）、`leave`、`rejoin`、`pause`、`unpause`、`finish`、`resume`（房主重开，回到这一回合的开头，前面的几步不算数；`people` 是那时谁坐哪，`fingerprint` 是那时的指纹） |
| `lineups`、`fights` | 开战时每个座位的阵容（出局的是 `[]`）；每一场是哪两个座位、`a` 的结果、各扣几点生命、战斗阶段的第几秒演完 |
| `after`、`outs` | 结算之后每个座位的生命、金币、连胜连败、名次；这一回合谁出局、第几名。没打到的是 `[]` |

**重演**（`VersusRecord.replay`，命令 `just versus-record <文件>`）：战斗规则、对局状态的版本和每回合、每次房主重开（`resume`）时的指纹都和现在一样时（`VersusRecord.replayable`），照记录里的先后重做每一步（人机的也照记录；准备、暂停、继续、提前结束只跟时间有关，跳过），每回合核对开始时每个座位的状态和牌库、自动的那几笔、开战的阵容、每场的结果、打完之后每个座位的样子、谁出局；对不上报是第几回合、哪个座位。
