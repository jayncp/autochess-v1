# 存档

> 活文档：存档放在哪、有哪些文件、字段、版本和升级规则。以后要存新内容时更新这里。
> 设置页面的布局见 [art-direction.md](art-direction.md) 第 5.8 节；计划和讨论见 [../plans/settings-save.md](../plans/settings-save.md)。

## 1. 位置

存档目录是 Godot 的 `user://`，项目设置里改成了固定的名字 `niuma_autochess`（`application/config/use_custom_user_dir`、`custom_user_dir_name`），和游戏名无关，以后游戏改名也不变。

| 平台 | 存档位置 |
|---|---|
| Windows | `%APPDATA%\niuma_autochess\` |
| macOS | `~/Library/Application Support/niuma_autochess/` |
| Linux | `~/.local/share/niuma_autochess/` |
| Android | 应用内部存储（`/data/data/<包名>/files/`），玩家看不到，卸载时一起删除 |

- 不支持修改位置。设置页面显示路径，PC 上可以复制、打开文件夹。
- 从编辑器运行（`just run`）用的也是这个目录，本机试玩的记录就是正式记录。
- 同一个目录里还有引擎自己的 `logs/`、着色器缓存这类，和存档无关。
- **Android 包名**：定为 `com.example.niumaautochess`（导出预设里还是旧的占位名，第一次导出时改）。之后再改就等于换了一个应用，存档会丢。0.x 版本用调试密钥打包：覆盖安装要求每次是同一个密钥，这台机器上的调试密钥文件要备份一份，换了密钥只能卸载重装，存档跟着丢。

## 2. 文件

| 文件 | 内容 | 代码 |
|---|---|---|
| `settings.cfg` | 设置 | `GameSettings`（`scripts/core/game_settings.gd`） |
| `save.json` | 进度 | `SaveData`（`scripts/core/save_data.gd`） |
| `run.json` | 冒险模式正在打的一局 | `RunSave`（`scripts/core/run_save.gd`） |

都是静态类。设置和进度启动时（场景管理器）读一次，改了立刻写；`run.json` 在每个存档点写，进冒险时读。文件路径是静态变量，测试和截图用各自的文件名（`test_*`、`capture_*`），不读写玩家的存档。

### settings.cfg

Godot 的 `ConfigFile`（文本）。缺的项用默认值，不认识的项和不合法的值忽略。

| 节 | 键 | 默认 | 说明 |
|---|---|---|---|
| `battle` | `speed` | `1.0` | 默认速度，0.5、1、2、5、20 之一。每场开战时读；战斗中可以临时切，临时切的不写回 |
| `board` | `compact` | `false` | 紧凑模式。只有这一个值，在齿轮菜单里切（闯关布阵、科研模式、战斗），切了立刻生效、立刻写回 |

### save.json

```json
{
  "version": 1,
  "levels": {
    "boar_rush": {"cleared": true, "first_cleared": "2026-11-11T16:52:25"}
  }
}
```

| 字段 | 说明 |
|---|---|
| `version` | 存档格式的版本，现在是 1 |
| `levels` | 闯关记录：关卡 id → 记录。没有记录的关卡不出现 |
| `levels.<id>.cleared` | 已通关。只有我方胜才算，平局、失败不算；科研模式的战斗不记 |
| `levels.<id>.first_cleared` | 第一次通关的本地时间，不显示；再次通关不改 |

- 关卡选择里已通关的关卡显示绿框和右上角的绿色对号。不做解锁，所有关卡一直都能进。
- 设置页面的"清除闯关记录"清空 `levels`，不动设置。

### run.json

冒险模式正在打的一局（规则见 [../plans/adventure-logic.md](../plans/adventure-logic.md) 3.7、3.8）。和进度分开，**只有一份**：

- 存档点只有两处：进入回合、选定对手。每个存档点整份覆盖。开战不存档（只把 `attempt` 加一写进去），所以战斗中途退出、"重来"读到的都是选定对手那一刻。
- 一局结束（出局、通关、止步）时删掉。局外的记录以后和局外货币一起做，不写进这里。

```json
{
  "version": 1,
  "battle_version": 12,
  "attempt": 0,
  "run": {
    "seed": "123", "difficulty": "easy",
    "player": {"version": 4, "turn": 3, "gold": 14, "life": 5, "max_life": 5, "pending_talents": [], "pending_cards": [], "hand": [...], ...},
    "foes": [{"code": "soldier / angel", "tier": 1, "system": "mixed", "pack": "star_2", "strong": false}, {...}],
    "picked": -1, "results": ["win", "loss"], "used": ["..."],
    "rng": {"seed": "...", "state": "..."}
  }
}
```

| 字段 | 说明 |
|---|---|
| `version` | 文件格式的版本，现在是 1 |
| `battle_version` | 写的时候的 `BattleSim.VERSION`：战斗规则变了，对手库的强度不再作数 |
| `attempt` | 这是第几次打这个对手（开战时加一，选定对手时清零）；不在 `run` 里，"重来"不退回 |
| `run.seed`、`run.difficulty` | 种子（字符串）和难度；读的时候按难度现读回合表、对手库和天赋（`data/adventure.json`、`data/opponents.json`、`data/talents.json`），三次天赋的品质顺序按种子重新抽（和开局时一样） |
| `run.player` | 玩家的对局状态 `RunState.to_dict()`：回合、金币、经验、等级、按玩家存的经济规则、这个回合是不是负债（回合开始时发完钱金币还小于 0）、牌库（含随机数）、商店、手牌（含效果牌）、队列、生命和上限、待选的天赋 `pending_talents`（排队，先来的先选：摆出来的 6 张天赋，每个位置明的和盖着的）、待选的牌 `pending_cards`（后来的在后面、先选：打开了的卡包摆出来的几张、天赋给的几张）、选了的天赋（每条的回合、第几次、谁给的、每条效果的计数、记住的牌、存入的金币）、天赋池（含随机数、删掉的）、三次天赋的品质（改过的）、玩家的随机数。天赋一直生效的（改数的条目、金币的下限、这个回合不能做的操作）不存，读的时候按 `data/talents.json` 现算。`RunState.VERSION` 现在是 4 |
| `run.foes` | 这个回合的两个对手（弱的在前）：阵容码（英文 id）、档、体系、赢了给的卡包、是不是强的 |
| `run.picked` | 选定了第几个，没选是 -1 |
| `run.results` | 打过的每个回合的结果：`win`、`draw`、`loss` |
| `run.used` | 这一局出现过的对手的阵容码（不再抽到） |
| `run.rng` | 对手和卡包的抽取用的随机数（种子和状态都是字符串，64 位整数经过 JSON 会丢精度） |

**不能重抽**：牌库、玩家、天赋池、对手四个随机数的状态都在存档里；两个对手和卡包、天赋的 6 张在进入回合时就抽好（天赋要在选对手之前选，重来改不了）；卡包打开时才抽，重进之后按同样的顺序操作，开出来的一样。

**读的时候**（`RunSave.check()`）：

| 情况 | 结果 |
|---|---|
| 没有存档 | `none` |
| 读不了、缺字段（先试 `.bak`） | `broken` |
| `version` 比游戏新，或 `run.player.version` 比 `RunState.VERSION` 新 | `newer` |
| `run.player.version` 比 `RunState.VERSION` 旧 | `old` |
| `battle_version` 和现在的不一样 | `rules` |

后四种这一局不能继续，由界面提示之后 `RunSave.clear()` 删掉。写法和 `save.json` 一样（先写 `.tmp`、留 `.bak`）。一局的存档不做升级：`RunState` 的格式改了（`RunState.VERSION` 加一），旧的直接作废（`old`）。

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
2. 改了已有字段的含义或结构时 `VERSION` 加 1，在 `SaveData.load()` 里按版本号逐级升级旧存档（1 → 2 → 3），下次保存时写成新版本。现在只有版本 1，还没有升级代码。`run.json` 不升级：`RunState.VERSION` 加 1 之后，旧格式的一局直接作废（`old`，见上面）。
3. 更新本文档的字段表，测试里加旧版本升级的用例。

以后可能要存的：局外货币和解锁的天赋（进 `save.json`）、重播。到时再定。
