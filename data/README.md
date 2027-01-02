# 数据格式

游戏数据都是 JSON。数值以这里为准；中文名在 `i18n/data.csv`，旧表格只作参考。
`CardDB`、`LevelDB` 加载时会校验字段和 id，出错时报错，测试也会因此失败。Rust 版结算（`engine/`）读同一份卡牌数据，校验相同；哪些写法合法、哪些报错，见 `tests/cases/card_checks.json`（两边的测试共用）。

**每个技能该不该带数值是固定的**，写错就在加载时报错：

| 写在哪 | 写法 |
|---|---|
| 基础技能（狂暴、集结……） | 正整数 |
| 带数值的词条：庇护（层数）、坚固、反噬 | 正整数 |
| 不带数值的词条：致命、协战、免疫致命，以及千机之匣这类没有参数的效果 | `null`（写了数值不报错，只看有没有） |
| 参数 `amount` | 正整数；获得不带数值的词条时必须写 `null` |

战斗力、序号、星级是整数。

## cards.json

一卡一行，按序号排列。没有的字段直接省略；技能字典写 `{}` 和省略等价。

| 字段 | 含义 |
|---|---|
| `id` | 英文 id，代码、卡图（`assets/cards/<id>.png`）、翻译 key（`card.<id>`）都用它 |
| `no` | 序号，4 位：类型（1 角色、2 装备）、星级、两位流水号。同星级按设计分组和种族顺序排，决定图鉴顺序 |
| `type` | `character` / `equipment` |
| `star` | 星级 |
| `races` | 种族列表（只有角色有），见 `CardDB.RACES` |
| `strength` | 战斗力。角色必填；装备的战斗力加到角色上 |
| `timing_1`、`timing_2` | 时机-1、时机-2：时机的列表（一格可以写多个），见 `CardDB.TIMINGS`，如 `["on_enter", "on_engage"]` |
| `skills_1`、`skills_2` | 基础技能-1、基础技能-2：`{技能 id: 数值}`，数值是正整数 |
| `special_skills` | 特殊技能：`{技能 id: 值}`，写法见下 |

**特殊技能的值**：

- 词条：带数值的写正整数（如庇护的层数 `{"shelter": 2}`），不带数值的（如致命）写 `null`。
- 带参数的写成字典，参数见 `CardDB.SPECIAL_PARAMS`：
  - `timings`：带时机的特殊技能在哪些时机生效，如 `{"awaken": {"timings": ["pre_battle"]}}`；
  - `skill`、`amount`：作用于哪个基础技能、数值，如队长 `{"on_trigger_boost": {"skill": "rally", "amount": 2}}`，二郎真君 `{"on_trigger_damage": {"skill": "inspire", "amount": 5}}`（伤害的点数）；神佑的层数、财富的金币数也是 `amount`：`{"bless": {"timings": ["on_enter"], "amount": 2}}`、`{"wealth": {"timings": ["on_enter"], "amount": 2}}`；
  - `scope`：范围，`self`（自身）、`allies`（己方全体）、`first`（开战时位于己方第 1 位的角色）、`self_and_second`（自身和开战时位于己方第 2 位的角色）、`self_and_front`（自身和前 N 位，N 是 `count`）；`timing`：作用于哪个时机（一个，不是列表）。如精灵公主 `{"extra_round": {"scope": "first", "timing": "pre_battle"}}`，神裁者 `{"on_timing_gain_all": {"timing": "on_enter", "amount": 3}}`（己方角色触发入场时，己方全体战斗力 +3）；
  - `count`：带位数的范围和对象（`self_and_front`、`next`、`enemy_first`）可以多写一个位数，1 到 4 的整数，不写等于 1。如金甲虎王 `{"extra_round": {"scope": "self_and_front", "count": 4, "timing": "on_engage"}}`（自身和前四位）；卡面上写成"一""两""三"（翻译表的 `count.<位数>`）；别的范围和对象不能写；
  - `times`：按次数算的效果（多结算一次 `extra_resolve`、多触发一轮 `extra_round`、额外获得一份 `copy_skills`）可以多写一个次数，正整数，不写等于 1。觉醒牌写 2，如觉醒的密林射手 `{"extra_resolve": {"scope": "self", "skill": "corrode", "times": 2}}`；别的效果不能写；
  - `target`：对象，`self`（自身）、`next`（下 N 位）、`allies`（己方全体）、`enemies`（对方全体）、`enemy_first`（对方前 N 位）。获得的 `skill` 可以是基础技能或词条，没有数值的词条 `amount` 写 `null`，如彼岸花妖 `{"grant": {"timings": ["pre_battle"], "target": "next", "count": 2, "skill": "lethal", "amount": null}}`，大王花 `{"damage_targets": {"timings": ["on_enter"], "target": "enemy_first", "count": 2, "amount": 10}}`（入场时对方前两位各受到 10 点伤害）；
  - `skill` 写 `"any"` 表示任意 / 所有基础技能（星辰法师、尤姆卡克斯）；
  - 只有一个数值的效果也写成字典，如千机魔女的倍数 `{"equipment_times": {"amount": 3}}`。
- 没有参数的描述型效果写 `null`，如千机之匣 `{"double_skills": null}`。
- 描述型特殊技能一种效果一个 id，卡牌之间只是参数不同；卡面文字在翻译表 `effect.<id>`，模板里的 `{参数名}` 换成参数（`{skill}` 显示技能名，`{skill_value}` 显示"腐蚀值"这样的技能值，任意基础技能时是"基础技能数值"；按次数算的效果的 `{times}` 是 `times.<效果>.<次数>` 的词，如"一次""两轮"）。有哪些效果、各属于时点里的哪一步，见 [battle-rules.md 6.3](../docs/design/battle-rules.md#63-特殊技能描述型)。

**格子**：时机、基础技能各两格，特殊技能一格。角色和装备都可以填任意格，通常角色填 1、装备填 2。
合并时装备那一格有内容就覆盖角色的，写 `"clear"` 表示清空，规则见 [battle-rules.md 第 2 节](../docs/design/battle-rules.md#2-卡牌和装备)。

```json
{"id": "tiger_man", "no": 1201, "type": "character", "star": 2, "races": ["beast", "human"], "strength": 8, "timing_1": ["on_engage"], "skills_1": {"rage": 2, "rally": 1}},
{"id": "holy_water", "no": 2210, "type": "equipment", "star": 2, "strength": 2, "skills_2": {"inspire": 2}},
{"id": "toad", "no": 1220, "type": "character", "star": 2, "races": ["nature"], "strength": 8, "timing_1": ["on_enter"], "skills_1": {"corrode": 6}, "special_skills": {"on_resolve_bonus": {"skill": "corrode", "amount": 1}}},
```

## awakened.json、awaken-templates.json

觉醒牌（规则见 [docs/design/awakening.md](../docs/design/awakening.md)），格式同 `cards.json`，每张角色一张，顺序相同。id 是原卡的 id 加 `_awakened`，序号、类型、星级、种族、时机和原卡相同，只有数值和 `times`、范围不同；卡图用原卡的，卡名是原卡名加 `*`（代码拼，不进翻译表）。

- **不要手改**：由 `just awaken` 按 `awaken-templates.json`（各角色的觉醒方案 `{角色 id: [战力, 基础技能, 特殊技能]}`，三个倍数各是 1、1.5、2）从 `cards.json` 生成。改了原卡或方案之后重跑，不然 `just tools-check` 的一致性测试会挂。
- 游戏里 `CardDB.all()`、`ids()` 只有原卡，`CardDB.card()` 两种都认；判断、换算觉醒用 `CardDB.is_awakened`、`base_id`、`awakened_id`，卡名用 `CardDB.card_name`。
- Rust 版只读 `cards.json`，要用觉醒牌时作为额外的卡传进去（`--cards ../data/awakened.json`，`tools/` 的搜索和整局模拟由 `awaken.py` 现算）。

## levels.json

闯关的关卡，按文件的先后排（规则和十关教学关见 [docs/design/levels.md](../docs/design/levels.md)）：

```json
{"id": "tut_engage", "group": "tutorial", "slots": 3, "diamonds": 1, "terms": ["on_enter", "on_engage", "rage", "corrode", "rally"],
 "enemy": [["tiger", ""], ["soldier", ""], ["sludge", ""]], "hand": ["sludge", "sludge", "soldier", "soldier"]}
```

- `group`：哪一组，`tutorial` 教学关（按顺序解锁，进关弹开场的文字）、`puzzle` 解谜关；关卡选择里一组一个标签页，组里的编号按文件的先后；
- `enemy`：敌方阵容，`[角色 id, 装备 id]`，没有装备写 `""`；
- `hand`：玩家可用的卡（角色和装备混在一起，按发牌的顺序）；
- `slots`（可选）：我方能用的卡位数，默认 7；其余卡位显示"未解锁"；
- `diamonds`（可选）：第一次通关给几个钻石，默认 0；
- `terms`（可选）：开场的框里"说明"那一栏列的时机和词条（时机、基础技能、不是描述型的特殊技能的 id），按写的顺序；
- 翻译：关卡名 `level.<id>`，开场的文字 `level_intro.<id>`（教学关要有；`[b]…[/b]` 是强调，`\n` 换段）。
- 加载时（`LevelDB`）检查卡、组、卡位数、钻石、`terms` 的 id；数据检查核对翻译。

## economy.json

经济规则里游戏要用的数（规则见 [docs/design/economy.md](../docs/design/economy.md)）。**不要手改**：由 `just economy export` 从经济表 `docs/design/economic-system.xlsx` 导出，改了表格之后重跑，不然 `just tools-check` 的一致性测试会挂。多人才用的（连胜连败、拍卖、扣血、天赋）在下面的 `versus_economy.json`，不要加进来：这个文件算在冒险的数据指纹里，动了旧的对局记录就不能重演。

| 字段 | 含义 |
|---|---|
| `odds` | 各等级（1–7 级）商店的一格出各星级（1★–5★）的概率，`odds[等级-1][星级-1]`，每级加起来是 1 |
| `slots` | 各等级的上阵人数 |
| `xp` | 升到下一级要的经验，`xp[等级-1]`（7 级是满级，没有） |
| `copies` | 牌库里每种牌几张：`{"character": [1★, …, 5★], "equipment": [...]}`；觉醒牌不进牌库，一张按 3 张原卡算 |
| `shop` | 商店一批的格子：`{"character": 角色格, "equipment": 装备格}` |
| `start_gold` | 开局的金币 |
| `round_gold`、`round_xp` | 第 2 回合起每回合给的金币、经验 |
| `refresh` | 手动刷新一次的价格（买、卖的价格都是星级，觉醒的卖 3 倍，不单独存） |
| `interest_step`、`interest_cap` | 利息：进入新回合时，按上一回合结束时手里的金币，每满 `interest_step` 给 1 个，最多 `interest_cap` 个（表里写成几档，导出时换成这两个数） |

## versus_economy.json

多人才用的规则的数（规则见 [docs/design/versus.md](../docs/design/versus.md) 第 2 节）。**不要手改**：同 `economy.json`，由 `just economy export` 从经济表的 PVP 页导出。和 `versus.json` 一起由 `RunConfig.load_versus` 读成一份（两个文件的字段不能重名）。

| 字段 | 含义 |
|---|---|
| `life` | 生命 |
| `players` | 一局的人数有哪几种 |
| `damage` | 没赢扣几点生命：回合数 × `turn` + `base`，输了另加对方活下来的角色数 × `unit`（平局双方各扣前两项） |
| `win_gold` | 赢一场给的金币 |
| `win_streak`、`loss_streak` | 连胜、连败另给的金币：第几项是连续几场（算上这一场），超出的按最后一项 |
| `auctions` | 拍卖：每项 `{turn: 第几回合, type: 类型, star: 星级}` |
| `talent_turns` | 选天赋的回合 |
| `talent_orders` | 几次天赋的品质（1 银、2 金、3 彩）的组合和概率 `{order, chance}`，一局开始时抽一种，全桌一样 |

## versus.json

多人的规则里不在经济表的那些（时间、配对、人机），手写。

| 字段 | 含义 |
|---|---|
| `build` | 备战多少秒：`seconds` 每 `every` 个回合一档（超出的按最后一档），天赋的回合另加 `talent` |
| `freeze` | 备战的最后几秒：别人的公开信息停住、准备不再变；都准备了就跳到这里 |
| `away` | 刚掉线的人在这么多秒里算没准备（这一局的钟，暂停时不走），过了还没回来，"都准备了"才不等他 |
| `battle` | 所有战斗都演完之后停 `result` 秒再结算 |
| `auction` | 拍卖：`seconds` 一共几秒，一张牌的最后 `extend` 秒里有人出价就顺延到出价后 `extend` 秒，最长 `max` 秒，结果停 `result` 秒 |
| `speeds` | 战斗的倍速：每项 `[从阶段的第几秒起, 几倍]`，从早到晚（`VersusClock`） |
| `cap` | 战斗最多演到阶段的第几秒：到了还没演完的直接显示结果 |
| `recent` | 配对时"最近"看几个回合，键是活着的人数（字符串）；没写的人数不管 |
| `pace` | 人机隔多久动一下（秒，每项 `[最短, 最长]`，随机）：`start` 进备战后做第一步、`step` 之后每一步、`bid` 拍卖开始后第一次出价、`rebid` 被顶掉后再出 |
| `bots` | 人机：`id`、`avatar` 头像（一张卡的 id），从前往后取没用过的，不少于一桌的人数。名字在翻译表 `bot.<id>`，不超过 6 个字 |

## opponents.json

冒险模式的对手库，`just balance trial export` 从模拟的对手池（`tools/balance/adventure/pool.json`）导出，不要手改：只留回合表（各难度、精英）用得到的强度分附近的（`tools/README.md`"冒险的对手曲线"）。一个数组，一套阵容一行，按强度分从低到高：`code`（阵容码，英文 id，觉醒牌是原卡 id 加 `*`）、`rating`（强度分，两位小数）、`kind`（`meta` 均衡的、`built` 凑出来的）。冒险模式（`AdventureRun`）每回合从里面抽两个对手，抽法见 `docs/design/adventure.md` 第 3 节；按强度分的段和类别看中文的阵容：`just opponents [段 …]`。测试核对每条都认得、回合表的每个目标分附近两类都够。卡牌的数值改了，强度分就不准了，要重新量、重新导出。

## adventure.json

冒险模式的回合表（规则见 `docs/design/adventure.md` 第 1、3 节，难度见第 8 节，数都是初值），`RunConfig.load_adventure` 读。

```json
{
  "pack_groups": {"race_low": ["beast_low", "human_low", "elf_low", "divine_low", "nature_low"], "race_high": [...],
    "mix_2": ["star_2", "star_2", "star_2", "star_2", "race_low", "equip_low"], "mix_4": [...]},
  "talent_orders": [[3, 3, 1], [3, 1, 3], [1, 3, 3], [3, 2, 2], [2, 3, 2], [2, 2, 3]],
  "difficulties": {
    "easy": {"life": 5, "retries": null, "share": {"weak": 0.8, "strong": 0.4}, "harder": 0, "talent_comp": 0, "mask": ["all"]},
    "medium": {"life": 4, "retries": 4, ..., "harder": 0.25, "mask": ["half"]},
    "hard": {"life": 3, "retries": 3, ..., "harder": 0.35, "mask": ["equip", "order", "half"]}
  },
  "diamonds": {
    "progress": {"5": 2, "10": 2, "15": 2},
    "strong": 1,
    "elite": 2,
    "clear": {"easy": 3, "medium": 6, "hard": 9}
  },
  "loss_gold": 7,
  "rounds": [
    {"weak": -31.0, "strong": -23.0, "gold": 2, "pack": "star_1", "talent": false, "event": {}},
    {"weak": -7.876, "strong": -5.527, "gold": 4, "pack": "mix_2", "talent": false, "event": {"count": 2, "elite_plus": 0.3}},
    ...
    {"weak": 4.828, "strong": 6.2, "gold": 0, "pack": "", "talent": false, "event": {}}
  ]
}
```

| 字段 | 含义 |
|---|---|
| `pack_groups` | 卡包的分组：回合表里写组名，抽到它时再在组里随机抽一种（种族包是哪个种族随机）；组里还可以写组，同一个写几遍就多几成的机会（`mix_2`、`mix_4`：2★、4★ 的位置三分之一换成种族包、装备包） |
| `talent_orders` | 一局三次天赋的品质（1 银、2 金、3 彩）有哪几种顺序：开局时随机一种，玩家看不到；平均每次的星数（7/3）是补偿的基准 |
| `difficulties` | 按难度各一份，从易到难（`easy`、`medium`、`hard`；这个先后就是选难度时的先后和解锁的顺序，`RunConfig.difficulties`）；`RunConfig.load_adventure` 把三档共用的 `rounds`、`pack_groups`、`talent_orders`、`diamonds`、`loss_gold` 并进去 |
| `life` | 生命（也是上限） |
| `retries` | 每个回合能重来几次：没赢（输了、平了）之后"调整阵容""重来这回合"共用，各算一次，进入新的回合回满（`AdventureRun.retry_limit`）；写 `null` 是不限（简单） |
| `share` | 弱、强对手里凑出来的阵容占多少（其余是均衡的） |
| `harder` | 第 4 回合起，对手的目标强度分整体加多少 |
| `talent_comp` | 天赋的补偿：拿到的天赋星数比平均多一星，对手的目标分加多少（这个回合选的天赋从下一个回合起算）；现在是 0（关掉） |
| `mask` | 对手的信息：每个对手从这几种看法里随机一种（只有一种时都是它）：`all` 全部、`half` 前一半、`equip` 装备未知、`order` 顺序未知（`AdventureRun.VIEWS`） |
| `diamonds` | 钻石（`docs/design/adventure.md` 第 11 节），三档共用：`progress` 活着过了第几回合（结算之后进到下一回合，输了没出局也算；键是回合，写成字符串）给几个、`strong` 打赢一个强对手给几个、`elite` 打赢一个精英给几个（不另算强对手）、`clear` 各难度通关给几个；`RunConfig.load_adventure` 把 `clear` 换成这一档的数 |
| `loss_gold` | 战斗没赢（输了、平了）扣 1 点生命时给的金币（结算时继续、首领的再战；`AdventureRun.payout_of`），三档共用 |
| `rounds` | 20 项，三档共用，第几回合：`weak`、`strong` 弱、强对手的目标强度分；`gold` 赢了强对手另给的金币；`pack` 这一回合的卡包（效果牌的 id 或分组），进入回合时抽一个，两个对手是同一个（弱对手输赢都给，强对手赢了才给，`docs/design/adventure.md` 第 1 节）；`talent` 有没有天赋；`event` 特殊事件（`docs/design/adventure.md` 第 7 节）：没有是 `{}`，有是 `{count: 摆出几个事件, elite_plus: 在这一回合办了精英，下一回合的精英比那一回合的强对手高几分}`，现在是第 5、9、13、15 回合各两个、高 0.3 分。最后一个回合只有首领（照 `strong` 抽），`gold` 是 0、`pack` 是 `""`，`weak` 不用。`weak`、`strong` 由 `just balance trial export --rounds` 从定下来的曲线写进来，试玩后可以直接改（改了重跑 `just balance trial export` 更新对手库）；`gold`、`pack` 直接改这里 |

## items.json

效果牌（`ItemDB`）：手牌里角色、装备之外的第三种牌：直接用的卡包（17 种）和天赋给的快速升级，还有对着一张牌用的 13 种（`kind` 是 `target`；规则见 `docs/design/adventure.md` 第 4 节）。不进 `cards.json`、不进牌库、不进阵容码；id 不能和卡牌重复（加载时检查）。不想要的可以卖出（丢掉），得 0 金币。名字和说明在翻译表 `item.<id>`、`item_desc.<id>`，卡图：卡包是 `assets/items/<id>.png`（512 见方、透明底，仓库外的 `../design-workspace/packs/` 生成，不要手改），别的是 `assets/ui/items/<id>.png`（`just art` 生成，`tools/autochess_tools/art/adventure.py`）；测试的数据检查核对每种都有。一种一行：

```json
{"id": "beast_low", "kind": "pack", "filter": {"type": "character", "races": ["beast"], "star": [1, 3]}, "count": 3, "star_weights": [1, 1, 1, 1, 1]}
```

| 字段 | 含义 |
|---|---|
| `id` | 种族包 `<种族>_low`（1–3★）、`<种族>_high`（3–5★），装备包 `equip_low`（1–3★）、`equip_high`（3–5★），星级包 `star_<星级>` |
| `kind` | 种类：`pack` 卡包（打开时按条件从牌库抽几种摆出来，选一张）；`level` 快速升级（立即升 1 级，经验留着）；`target` 对着一张牌用（见下） |
| `max_level` | 快速升级：这一级及以下才能用（`level_up` 是 7，`level_up_low` 是 5） |
| `filter` | 卡包抽哪些牌：`type` 类型、`star` 星级（一个数或 `[最低, 最高]`）、`races` 种族（有一个就算），写法同 `CardPool.card_filter` |
| `count` | 摆出几种（不够有几种出几种） |
| `star_weights` | 各星级（1★–5★）的倍数，乘在剩余张数上；现在都是 1 |
| `target` | 对着一张牌用的：能对谁用，`type`（`character` 角色、`equipment` 装备，只能写一种：拖的时候框画在哪、对谁用才不会两可；两种都认的只给特殊事件，只能点选；测试的数据检查核对）、`star`（一个数或 `[最低, 最高]`，不写是都行）。角色可以在场上或手牌里；装备可以单独在手牌里，也可以装在角色身上 |
| `do` 和参数 | 对着一张牌用的：做什么，是 `RunEffects` 里"对着一张牌做"的一种（天赋不能直接用，特殊事件也用这几种）：`copy` 获得一张它的普通版（不带标签）；`evolve` 变成高 1 星的随机一张（同类型）；`reroll` 变成同星级的另一张随机的（同类型，这一局的卡池里没有别的时不能用）；`swap` 从牌库抽 `count` 张同星级的别的角色摆出来（占商店的位置），选一张原地换掉它；`tags` 给它打上 `tags` 这几条标签（`CardTags` 的写法，不写 `source`：来源是这张效果牌；每一条都要加得上这张卡自己，不看装备：基础技能的加成要卡上有基础技能，写了 `skill` 的要有那一种，`CardTags.fits`）；`random_timing` 附加一个随机的、自己没有的时机（按角色自己的卡和身上的标签算，不看装备；三个都有的不能用）；`kin` 获得 `count` 张和它有共同种族的随机角色（星级按现在等级的商店概率）。变掉的牌标签、觉醒、身上的装备都留着 |

```json
{"id": "protein", "kind": "target", "target": {"type": "character"}, "do": "tags", "tags": [{"kind": "strength", "amount": 15}]}
```

## events.json

特殊事件（`EventDB`，规则见 `docs/design/adventure.md` 第 7 节）：一个事件一项，现在七个：补给 `supply`、复制 `copy`、特训 `training`、变化 `change`、熔炼 `smelt`、精英 `elite`、魔鬼交易 `devil`。名字和说明在翻译表 `event.<id>`、`event_desc.<id>`，选项的名字 `event_option.<事件>.<选项>`；图标 `assets/ui/events/<id>.png`（`just art` 画的，`tools/autochess_tools/art/adventure.py`）。事件回合进商店时从这里抽两个（办过的不出，`min_life` 不够的不出）；怎么走在 `RunState`（`offer_events`、`choose_event`、`event_step`、`skip_event`）。

```json
{"id": "copy", "steps": 1, "skip": true, "target": {"type": ["character", "equipment"]}, "price": [1, 3, 6, 10, 15], "act": {"do": "copy"}}
```

| 字段 | 含义 |
|---|---|
| `id` | 事件的 id |
| `steps` | 最多办几步：0 是选了就办完（魔鬼交易、精英）；1 是办一次就完（补给、复制、特训）；2 是最多两次、办过一次可以停（变化、熔炼） |
| `skip` | 选了之后（一步都没办）能不能放弃；放弃了这一次就没了，这个事件以后还能出。`steps` 是 0 的写 `false` |
| `min_life` | 生命至少几点才出（魔鬼交易是 2：只剩 1 点时不出） |
| `effects` | 选定时马上做的（魔鬼交易的代价和奖励）：几条一次性的效果，写法同天赋的"做什么"（不写 `when`），见下 |
| `options` | 几个选项（补给的五样、特训的三样），每项 `{id, effects}`（选了就给）或 `{id, act}`（还要选目标）；办一步就是选一个 |
| `target`、`act` | 对着牌做的：`target` 能对哪些牌做（`type` 一种或几种（几种的只能点选，效果牌只能写一种）、`star` 星级或 `[最低, 最高]`、`awakened: false` 觉醒的不行；手牌和场上的都行，装备也可以是角色身上的），`act` 做什么（`RunEffects` 里"对着一张牌做"的一种，同效果牌的 `do`）。只有一种做法的写在事件上，几样的写在每个选项上 |
| `pair` | 为 `true` 时一步要选两张同类型、同星级的（熔炼） |
| `price` | 办一步花多少金币：一个数，或 1★–5★ 各一个（按目标的星级） |
| `elite`、`reward` | 精英：`elite: true`，`reward` 是赢了给的（几条一次性的效果，随回合变的数按打精英的那个回合取：`AdventureRun.elite_reward`；事件卡上写的是下一回合的，`EventDB.on_turn`）；下一回合只有一个对手（`AdventureRun`）。现在的精英给两个那一回合的卡包那一档的星级包（至少 3★）和那一回合强对手的金币加 6：回合表（`adventure.json`）的 `pack`、`gold` 改了要跟着改 |

**随回合变的数**：任何一个值都可以写成 `{"by_turn": [[从第几回合起, 值], ...]}`（第一项从第 1 回合起、往后递增），用的时候取起始回合不超过这一回合的最后一项（`EventDB.at_turn`）。魔鬼交易的奖励、精英的奖励（两个那一回合的卡包那一档的星级包，至少 3★；强对手的金币加 6）按它写。

**事件用的效果**（也登记在 `RunEffects` 里，天赋也能用）：`life`（`amount` 恢复或扣掉几点生命，`cap` 上限加减几点；只恢复时生命满了不能选）、`pack`（`packs` 几个卡包或分组里随机拿 `count` 个）；对着牌做的 `smelt`（熔炼：两张回牌库，摆出 `count` 张高 1 星、同类型的选一张）。别的用天赋已有的 `gold`、`xp`、`free_refreshes`、`card`，和效果牌的 `copy`、`tags`、`random_timing`、`swap`（变化：角色、装备都行）。

## derived.json

衍生卡（`CardDB.is_derived`）：天赋、效果牌给的、商店里不卖的牌，格式同 `cards.json`，名字在翻译表 `card.<id>`（阵容码认得）。不进牌库（买不到、卖了不回牌库）、图鉴不列（`CardDB.all()` 里没有）；没有卡图时卡面显示图标。现在是两件成长装备：`growth_gear_1`（成长装备 I，3★，不带战斗力）、`growth_gear_2`（成长装备 II，3★，战斗力 12），特殊技能都是 `grow_each_round`（每回合开始时，携带的角色战斗力永久 +6；战斗外的效果，见 `docs/design/battle-rules.md` 6.3）。成长装备就是一件普通装备，复制、重铸、进化照常。同一种的几档在卡名后面加罗马数字（"成长装备 I""成长装备 II"），卡名同样要过阵容码的规则。

## skins.json

卡牌的皮肤（`SkinDB`，规则见 `docs/design/adventure.md` 第 11.2 节）：只换卡图。一张一行，按这个先后列在图鉴的皮肤分区里；加载时校验，测试的数据检查也核对。

```json
{"id": "monkey_king.ink", "card": "monkey_king", "series": "ink", "quality": "epic", "unlock": {"clear": "hard"}}
```

| 字段 | 含义 |
|---|---|
| `id` | "卡的 id.系列的 id"，不能重复 |
| `card` | 哪张卡：原卡的 id（角色或装备，不能是觉醒牌、衍生卡）；觉醒牌用原卡的皮肤 |
| `series` | 系列的 id（不带点）；名字在翻译表 `skin.<系列>`（"国风墨韵"），对外的名字是"卡名-皮肤名"；不同的卡可以用同一个系列 |
| `quality` | 品质：`common` 普通、`rare` 精良、`epic` 史诗、`legendary` 传说、`collector` 典藏（`SkinDB.QUALITIES`；名字 `skin_quality.<品质>`，颜色见 `docs/design/art-direction.md` 3.10） |
| `unlock` | 怎么得，只写一项：`{"buy": 价格}` 用钻石买；`{"clear": 难度}` 冒险这一档第一次通关（条件的说法 `skin_unlock.clear`）；`{"levels": "tutorial"}` 这一组关卡全部通关（`skin_unlock.levels.tutorial`） |

图在 `assets/skins/<卡>/<系列>.png`（透明底 512，仓库外的 `../design-workspace/skins/` 生成，不要手改）；没有图时加载报错。

## update_notes.json

更新公告（`UpdateNotes`，面板见 `docs/design/ui.md` 6.11）：一版一项，新的在前；改游戏的版本号时在这里加一项。不是一局用到的数据，不算进数据的指纹。

```json
{"version": "0.3.1", "date": "2026-12-20", "notice": "旧存档不能继续。",
 "groups": [{"type": "adventure", "items": ["最后一个回合只有一个[b]首领[/b]。", "……"]}]}
```

| 字段 | 含义 |
|---|---|
| `version` | 版本号 `x.y.z`，不带 `-alpha`：游戏的版本去掉 `-alpha` 再比，0.3.1-alpha 和正式的 0.3.1 用同一项；不能重复，按新到旧排 |
| `date` | 日期 `YYYY-MM-DD` |
| `notice` | 可以没有：一行提醒（"旧存档不能继续"），显示在这一版的最上面 |
| `groups` | 几个分组，按写的先后显示；每组正好两个字段：`type` 类型，`items` 几条文字 |

- 分组的类型是固定的几种：`adventure` 冒险、`cards` 卡牌、`ui` 界面、`fixes` 修复、`other` 其他。名字在翻译表 `i18n/ui.csv` 的 `ui.update_notes.kind_<类型>`，加一种就加一个 key。
- 每一条和提醒的正文是中文，直接写在这里，不走翻译表（以后要多语言再按语言分文件）。条目里 `[b]……[/b]` 是强调（粗体淡金，同首次打开的对话框）；提醒不用 `[b]`。
- 正文用到的字也算进字体的子集（`just fonts`），测试的字体检查一起核对。
- 测试的数据检查（`UpdateNotes.problems`）：字段齐全、没有多的字段，版本号不重复、按新到旧排，日期的写法，分组的类型都在翻译表里，游戏现在的版本（去掉 `-alpha`）有一项。

## talents.json

天赋（`TalentDB`，规则见 `docs/design/adventure.md` 第 5 节）：一条一行，现在是天赋表 v3 里"第一批"的 135 条（`t001`–`t138`，其中 `t065`–`t067` 删掉了）、"第二批"里战斗力加成、种族和阵容条件的 16 条（`t139`–`t154`）、给效果牌、成长装备、全场进化、手里的牌每回合变的 24 条（`t155`–`t178`）和战斗结束时的 1 条（`t179`，草稿 201）。说明在翻译表 `talent_desc.<id>`（里面的数写成占位符，见下面），名字 `talent.<id>`（还没起），类别的名字 `talent_category.<类别>`。改了要跑 `just talents` 重写实装表 `docs/design/talent-workbook.xlsx`（测试会核对）。

```json
{"id": "t011", "draft": 11, "category": "resource", "quality": 1, "stages": [1, 2], "solo": true, "multi": true, "effects": [{"when": "now", "do": "gold", "amount": 3}, {"when": "round_start", "do": "gold", "amount": 2, "limit": 5}]}
```

| 字段 | 含义 |
|---|---|
| `id` | 实装的编号 `t001`…：每一批按草稿表的顺序，后一批接在后面（已经用了的编号不改：存档、对局记录里记的是它） |
| `draft` | 草稿表（天赋表 v3）的编号 |
| `category` | 类别（界面的图标）：`resource` 直接给资源、`income` 每回合的收入、`interest` 利息和存钱、`life` 胜负和生命、`level` 升级、`shop` 商店和买卖、`character` 给角色牌、`equipment` 给装备牌、`awaken` 觉醒和复制、`item` 道具牌、`power` 战斗力加成、`race` 种族和阵容条件、`gamble` 变化和赌博 |
| `quality` | 品质：1 银、2 金、3 彩 |
| `stages` | 能出现在第几次天赋（1、2、3，对应第 3、7、11 回合） |
| `solo`、`multi` | 单人、多人里出不出现；冒险模式的天赋池只取 `solo` 的，多人只取 `multi` 的 |
| `requires` | 出现的条件（可以不写）：`next_quality` 下一次天赋的品质要在这几个里（"下一个天赋品质升 / 降一档"用） |
| `effects` | 效果，一条是 `{when, do, 参数}`，见下面 |

**什么时候**（`when`）：`now` 拿到时；`always` 一直生效（只能配 `modifier`、`gold_floor`、`block`、`team`）；`round_start` 之后每回合开始时（不含选的那个回合）；`reach_level` 等级到了 `level`（已经到了就立刻，只一次）；`level_up` 升级时（买的、经验够了自动升的、快速升级都算）；`refresh` 刷新商店时（花钱的和免费的，不算进入回合的和天赋刷的）；`buy` 买牌时；`awaken` 合成觉醒时；`battle_end` 每场战斗结束时（结算时一次，赢、平、输都算；重来的那几次不算）。

**计数和计时**（都可以不写）：`after` 选了之后第几个回合起（`round_start`，默认 1）；`turns` 只在这几个回合（`round_start`）；`every` 每发生几次触发一次；`limit` 一共触发几次；`chance` 触发的概率。一直生效的 `block` 用 `rounds`、`debt`（见下表）。

**一直生效的**（`modifier`、`gold_floor`、`block`、`team`）不写进存档：选了天赋、读档、进入回合时，从选了的天赋现算（`TalentEngine.rebuild`），所以调了数值，进行中的一局读档之后就是新的。全队的加成（`team`）给哪些牌、给多少，按场上的阵容每次现算。

**做什么**（`do`）：

| `do` | 参数 |
|---|---|
| `gold`、`xp`、`free_refreshes` | `amount` 数量 |
| `modifier` | `stat`（`RunState.STATS` 里的）、`op`（`add`、`mul`、`set`）、`value`：改数的条目 |
| `gold_floor` | `value`：金币的下限（透支，几个取低的） |
| `block` | `ops`（`buy`、`refresh`、`level_up`、`sell`）：不能做的操作；`rounds` 只在从选的那个回合起几个回合；`debt` 为 `true` 时只在负债的回合（回合开始时发完钱、天赋做完，金币还小于 0） |
| `card` | 给牌：`card` 指定的 id（卡牌或效果牌；`kept` 是这条天赋记住的那张，`event` 是买的那张），或者 `filter` 按条件随机（写法同卡包；`star` 可以写成数量）；`count` 几张；`same` 几张同一种；`each` 这一局卡池里符合的每种 1 张；`awakened` 觉醒的；`odds` 按高几级的商店概率先定星级；`keep` 记住给的第一张 |
| `pick` | 从几张里选 1 张：`filter`、`count` 摆几张、`gain` 选中的拿几张、`awakened` |
| `shop` | `star`：刷一次商店，都是这个星级 |
| `shop_card` | 从商店随机拿走一张（不花钱，不算买） |
| `deposit` | 存入：手里的金币都拿走，记在这条天赋上（取回用 `amount: {"of": "stored", …}`） |
| `random_talent` | `quality`：随机得到另一条这一次能出、这个品质的天赋的效果（记作它给的，是额外的天赋，补偿不算；写在事件里时记作那个事件给的，"这一次"按自己选了几次天赋算） |
| `next_quality` | `amount`：下一次天赋的品质升（+1）或降（−1）一档 |
| `team` | 全队的加成（一直生效，不存在牌上，只算场上的牌）：`tag` 给什么、`to` 给谁、`per` 按数量算、`need` 条件，见下 |
| `tag` | 给场上的牌打一条标签，存在牌上（"每回合开始时，上场的角色战斗力永久 +1"）：`tag`、`to`；同一条天赋再给就是次数加一 |
| `each` | 对一片牌各做一次"对着一张牌做"的效果：`zone`（`lineup` 场上的角色；`hand` 手牌里的角色和单独的装备，效果牌、角色身上装着的不算）、`act`（`{"do": "evolve"}` 这样的一项，写法同效果牌的 `do` 和参数）。全场进化（拿到时）、手里的牌每回合变（每回合开始时） |

**全队的加成**（`team`、`tag`，规则见 `docs/design/adventure.md` 6.2）：

```json
{"when": "always", "do": "team", "to": {"race": "beast"}, "need": {"kind": "race", "race": "beast", "at_least": [3, 5]}, "tag": {"kind": "skills", "skill": "rage", "amount": [2, 4]}}
```

- `tag`：一条加成的标签（`CardTags`，不写 `source`，来源就是这条天赋）：`{"kind": "strength", "amount": 5}` 战斗力；`{"kind": "skills", "amount": 1}` 每个基础技能（加 `skill` 只加那一种，牌上没有就不加）；`{"kind": "timing", "timing": "pre_battle"}` 多一个时机；`{"kind": "keyword", "keyword": "shelter", "amount": 1}` 词条（没有数值的 `amount` 写 `null`）；`{"kind": "awaken", "timing": "pre_battle"}` 这个时机唤醒。战斗力、基础技能加到角色（或装备）本身、合并之前加（千机之匣、千机魔女照样乘）；时机、词条、唤醒是合并之后最后一步"附加"的，不受角色自己的特殊技能和装备影响。
- `to` 给谁（几个一起写是都要满足；不写是场上全体）：`race` 种族、`bare: true` 没有装备的、`awakened: true` 觉醒的、`star` 星级；`nth` 是符合的里面开战时的第几位（空着的卡位不算）。
- `per` 按数量算（写法同 `to`，不能写 `nth`）：场上每有 1 名符合的，标签的次数加一份（一名都没有就不给）。
- `need` 条件，`kind` 是哪种：`race`（`race` 这个种族上场几名以上）、`races`（上场的角色有几个以上不同的种族）、`same_race`（上场的角色都有同一个种族）；`at_least` 写一个数或几档（从小到大，不写是 1），几档时 `tag` 里的数写成一样多的几个，满足了第几档取第几个（"改为"）。
- "给谁"、条件各在 `TeamBonus` 的一张登记表里（`UNIT_FILTERS`、`NEEDS`），标签的种类在 `CardTags.KINDS`，加一种只动那一处。

**数量**（`amount`、`card` 的 `star`）：整数；`[最小, 最大]` 均匀随机；`{"dice": 3, "sides": 6, "times": 3}` 掷骰子，点数之和乘 `times`；`{"of": …, "step", "times", "add", "max"}` 按 `of` 算（`gold` 手里的金币、`level` 升到的等级、`star` 这件事那张牌的星级、`stored` 存入的金币、`field` 场上的角色有几名，可以写 `to` 只数符合的，写法同全队的加成）：`floor(of / step) × times + add`，不超过 `max`。

**说明里的数**：翻译表里写占位符，显示时按这条天赋的效果填（`TalentDB.desc`；实装表也用它，调一个数只改 `talents.json`）。

- 写法 `{第几条效果.参数}`，效果从 0 数，可以接着写子参数：`{0.amount}`、`{1.filter.star}`、`{0.amount.max}`；几个数的写第几个（从 0 数）：`{0.need.at_least.1}`、`{0.tag.amount.1}`。没写的参数按默认值填（`count`、`gain`、`after`、`step`、`times` 是 1，`add` 是 0），所以"获得 1 张"也写成 `{0.count}`。
- 整数照写，负数用"−"（`−10`）；后面加 `:abs` 写绝对值（"花费减少 `{0.value:abs}`"）。
- 小数是比例，写成百分数（`0.45` → `45%`）。
- 数量的范围 `[4, 18]` 写成 `4–18`；别的列表（`turns`）用顿号隔开（`7、11、15`）。
- 骰子、`{"of": …}` 整个填不了，写到子参数：`{0.amount.dice}`、`{0.amount.times}`、`{0.amount.step}`、`{0.amount.max}`、`{0.amount.add:abs}`。
- 给的是指定的卡牌（`card` 写 id）时，可以接着取那张卡的数据：`{0.card.strength}`、`{0.card.special_skills.grow_each_round.amount}`（成长装备的战斗力、每回合加多少），调卡牌数据时说明跟着变。效果牌的数（"战斗力永久 +15"）现在还是手写的。
- 解释规则用的、数据里没有的数照样手写（"选 1 张"、"最高 7 级"）。测试核对每个占位符都填得上、填完不剩占位符。

例：`t011` 的说明写成 `获得 {0.amount} 金币；之后 {1.limit} 个回合，每回合开始时获得 {1.amount} 金币`。

**说明的写法**（先用着，定版时再细修；新加的天赋照这个写）：

- 选了就得到的不写"立刻"，直接写"获得……"；以后才给的写明时候（"3 个回合后""每回合开始时""升到 5 级时"）。
- 不写主语，默认说的是拿这条天赋的人（"利息翻倍"，不写"你的利息翻倍"）；说到对手时写明。
- 顿号连并列的东西（"获得 2 张随机 1★ 角色、5 金币"），不用"和""以及""并"；逗号连一句话里的前后两半；分号隔开相对独立的几部分（现在给的；以后给的；一直生效的）。
- 随机的牌写"N 张随机 X★ 角色"（装备、觉醒角色同样：`随机 X★ 觉醒角色`）；几张是同一种写"N 张相同的随机……"。数量随机的写"随机获得 4–18 金币"。
- 用词：手牌里拿来用的那种牌叫"效果牌"；商店里的牌写"角色或装备"；天赋的三次不叫"阶段"。
- 对着一张牌用的效果牌：说明（`item_desc`）写"对……使用，……"（"对角色使用，战斗力永久 +15"）；天赋给它时在名字后面的括号里带上这一句（"获得 1 张蛋白粉（对角色使用，战斗力永久 +15）"）。
- 全队的加成写"上场的角色"（只算场上的，手牌里的不算），每张都加的写"各"（"上场的角色战斗力各 +5"）；种族条件写"上场 3 名以上动物时"；开战时的位置写"开战时位于第 1 位的角色"。
- 加成的两种说法（规则见 `docs/design/battle-rules.md` 第 2 节）：直接写数的（"战斗力 +5""狂暴值 +2"）是加到角色（或装备）本身、合并之前加的；合并之后最后一步给的时机、词条（庇护、唤醒）一律写"附加"（"神族各附加 1 层庇护""第 3 位精灵附加：战前唤醒下一位"），不写"获得"（"获得"是战斗中的效果）。"附加"是一个词条（`keyword.attach`、`keyword_desc.attach`），细看面板的"加成"一栏里附加的那几行能点出它的说明。

每种"什么时候"、一直生效的"做什么"在 `TalentEngine`（`scripts/core/talent_engine.gd`）的登记表里各是一项（听哪种事、怎么判断；参数的校验、现算），一次性的"做什么"在 `RunEffects`（`scripts/core/run_effects.gd`，和事件、效果牌共用；参数的校验、执行），加一种只动那一处。写法由 `TalentDB` 加载时按登记表校验，测试核对每条都认得、每种时机和效果都有天赋用到。
