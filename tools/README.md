# Python 工具

分析和平衡实验。这里不实现战斗规则：批量模拟默认用 Rust 版结算（`engine/`，通过 Python 绑定 `autochess_engine`）；规则的基准实现是 GDScript 版（`scripts/core/battle_sim.gd`），两边逐场一致，Godot 后端留给对拍用。

## 使用

- 环境：用 uv 管理。第一次运行 `just` 命令时会自动创建 `tools/.venv`，并编译 Rust 版的 Python 绑定（要先装 Rust，见 `engine/README.md`；Rust 源码变了会自动重新编译）。
  要手动同步环境时用 `uv sync --all-groups`（只写 `uv sync` 会删掉美术素材用的依赖组）。
- Godot 路径默认是 `/Applications/Godot.app/Contents/MacOS/Godot`，可用环境变量 `GODOT` 覆盖。
- 想用 Godot 版跑批量模拟（比如核对结果），设环境变量 `AUTOCHESS_BACKEND=godot`（`sim.py` 的 `simulate` 不指定后端时看它）。
- `just tools-check`：ruff 检查和格式、ty 类型检查、pytest。提交前在本地运行（CI 目前停用）。

## 模块

| 模块 | 内容 |
|---|---|
| `data.py` | 读 `data/cards.json` 和 `i18n/data.csv` |
| `sim.py` | `simulate(对局列表, extra_cards, workers, backend)`：默认用 Rust 版（Python 绑定，多核），`backend="godot"` 时调 `cli/sim.gd`（拆给多个 Godot 进程）。`extra_cards` 是只在本次模拟有效的额外卡牌，比如白板单位、某张卡的不同数值版本。`engine(extra_cards)` 返回 Rust 版的引擎，大批量时用它的 `simulate_ids`（编号数组，见 `engine/README.md`）。`run_godot`、`run_engine` 分别用 Godot 版、Rust 版的命令行跑一批对局，返回原样的结果行（可带 `--trace` 等参数） |
| `lineups.py` | 随机对局（固定种子）：每方 1–7 人、各星级的正式卡、允许同名卡；机制密集的对局多从带特殊机制的卡里抽 |
| `diff_sim.py` | 对拍（`just diff-sim`）：同一批随机对局分别用两个版本跑，逐场比较，不一致时用简要轨迹找出第一处不同 |
| `bench.py` | 测速（`just bench`）：Rust 版单线程、多线程和 Godot 版单进程的场/秒 |
| `doc_links.py` | 文档的链接检查（`just doc-links`）：Markdown 的相对链接和锚点、反引号里的仓库内路径、代码里写的 `docs/` 路径都指得到，写了节号的目标里有这一节；存档里断的单独列出 |
| `balance/` | 数值试验：分阶段的阵容搜索（见下面"数值试验"） |
| `economy/` | 经济系统的估算：一套阵容的期望花费、第几回合凑齐（见下面"经济系统的估算"） |
| `awaken.py` | 卡牌觉醒：按方案从原卡生成觉醒的卡（见下面"卡牌觉醒和按金币约束的搜索"） |
| `workbook.py` | 卡牌设计表里由正式数据生成的几页（`just workbook`，见下面"设计表"） |
| `talents.py` | 天赋的实装表（`just talents`，见下面"设计表"） |
| `art/` | 美术素材生成（依赖组 `art`：fonttools、resvg-py）：`fonts.py` 字体子集，`icons.py` 图标，`ornaments.py` 卡牌边框和法阵，`ui.py` 控件和卡面面板贴图，`fx.py` 战斗飘字的饰板，`adventure.py` 冒险模式的图标（生命、回合进度、王冠）、效果牌的卡面和不是卡包的效果牌的卡图，`talents.py` 天赋的图标（13 个类别 × 3 种品质）和天赋卡的正面、背面。用 `just fonts`、`just art` 运行，规范见 `docs/design/art-direction.md` |

## 经济系统的估算

规则的数字在 `docs/design/economic-system.xlsx`，工具直接读它；方法和读法见 [`docs/design/economy.md`](../docs/design/economy.md)。

都用 `just economy <模块> [参数]` 运行（等于在 `tools/` 下 `uv run --group balance python -m autochess_tools.economy.<模块>`）：

| 模块 | 内容 |
|---|---|
| `price [阵容目录]` | 给阵容搜索存下的均衡阵容（默认 `balance/pools`）算期望花费、花费的分布、第几回合凑齐，写到 `balance/runs/economy.json`。`--shops 5/1,4/2`、`--round-xp 2,3` 可以一次比较几种商店格子数、每回合经验（其他的数改表格）；`--runs` 每套阵容每种打法模拟几次（默认 500）；`--workers` 进程数（默认一半核心） |
| `report <输出.html> [结果.json]` | 把结果做成一页图表 |
| `export` | 把游戏要用的数（各等级的概率、上阵人数、升级经验，牌库的张数，商店的格子，金币、经验、刷新、利息）写成 `data/economy.json`，多人才用的（PVP 页的生命、扣生命、赢一场、连胜连败、拍卖、天赋的回合和品质）写成 `data/versus_economy.json`。改了表格之后重跑，`just tools-check` 的一致性测试会核对 |
| `budget` | 标定各回合的累计预算（期望花费多少的阵容平均在这个回合凑齐），写到 `balance/budgets.json`，按金币约束的搜索从它读。改了经济表里的收入、天赋、概率之后重跑，笔记本上一分多钟 |

`model.py` 是算法：`load()` 读表格，`Plan(经济, target(阵容))` 是动态规划（`.cost` 期望花费），`simulate(plan, rng, timed, reserve)` 照规则抽卡。

改了表格之后：`just economy price`，再 `just economy report ../docs/design/economy-report-<日期>.html`。六个阶段两千多套阵容，笔记本上十几分钟；要更多的模拟次数就放到服务器上（方法同下面"在哪里跑"，另外要带上 `docs/design/economic-system.xlsx`）。

## 设计表

两本表都由数据生成，测试核对是最新的。

- `just workbook [设计表] [整局模拟的报告]`：重写设计表里由正式数据生成的几页。"角色""装备"两页已实现的行按 `data/cards.json`、翻译表、卡图现算（特殊技能是卡面的写法），手写的"备注""来源角色"按 id 带过去，黄色分隔行下面的新设计原样留着；"出场率"页取报告（默认 `docs/design/lobby-report-2026-11-29.md`）里"每张牌上过场的玩家"那张表。改了卡牌数据、卡名或加了卡图之后重跑，测试会核对表和现算的一样。"说明""词条"两页是手写的。
- `just talents`：按 `data/talents.json` 和翻译表整本重写天赋的实装表 `docs/design/talent-workbook.xlsx`（"天赋"页一条一行：编号、名字、类别、阶段、品质、单人多人、说明、草稿编号、效果的写法；"说明"页解释各列和写法）。说明里的数是占位符，由游戏里的 `TalentDB.desc` 填（跑 `cli/talent_descs.gd`，要有 Godot），表里的和游戏里显示的是同一个函数填的。改了天赋的数据或文字之后重跑；`tests/test_talents.py` 核对表是最新的、每条的说明都填上了（找不到 Godot 时跳过）。改了说明还可以跑 `just talent-fit`，看天赋卡上放不放得下（`cli/talent_fit.gd`）。

## 卡牌觉醒和按金币约束的搜索

规则见 [`docs/design/awakening.md`](../docs/design/awakening.md)，方法和第一轮的结论见 [`docs/plans/archive/gold-search.md`](../docs/plans/archive/gold-search.md)。

- 各角色的觉醒方案在 `data/awaken-templates.json`（游戏数据的来源）：`{角色 id: [战力, 基础技能, 特殊技能]}`，三个倍数各是 1、1.5、2。
- `just awaken [设计表] [方案]`：按方案写游戏读的 `data/awakened.json` 和给 Godot 测试核对卡面的 `tests/cases/awakened_texts.json`，再把各角色的方案、原版和觉醒后的数值写进设计表（默认 `docs/design/card-workbook.xlsx`）的"觉醒"页，整页重写。改了方案或卡牌数据之后重跑；`tests/test_awaken.py` 核对这两个文件是最新的。
- `just balance gold run <回合> [--minutes N] [--threads N] [--out 目录] [--fresh]`：搜一个回合档（5、8、11、14、17、20）。每一轮都存盘（默认 `balance/runs/gold/<回合>.json`），到时间或收到中断信号时跑完当前这一轮就停，再跑会接着来；日志里"最强回应"的得分越接近 0.5 越收敛，出现"搜索完成"才算收敛。`--templates` 换一份方案，`--uniform 2 2 1` 全部角色用同样的三个倍数；换方案时要换 `--out`。
- `just balance gold report <回合> [--forced] [--out 目录] > 目录/<回合>.md`：从存盘出报告，搜索没跑完也能出；`--forced` 加上每张卡必须带时的最好得分（慢）。
- `just balance gold_trend <输出.html> <说明> <报告目录> <方案.json>`：把六档带 `--forced` 的报告做成一页趋势图（角色分合计、普通、觉醒）。
- `balance/runs/gold/` 是第一轮定版的存盘和报告（不进 git）。
- 在服务器上跑：六档各开一个进程，`--threads` 加起来不要超过能用的核心；另外要设 `OPENBLAS_NUM_THREADS`、`OMP_NUM_THREADS`、`MKL_NUM_THREADS`（如 2），不然求均衡时 numpy 每个进程会再开几十个线程。要停就等它跑完当前这一轮（中断信号），或者直接强杀（存盘是上一轮的，不会坏）。要带上 `docs/design/economic-system.xlsx`。

## 整局模拟

几个玩家各按一种打法，照经济表的规则打完整局（共用牌库、刷商店、买牌、升级、合成觉醒、财富给金币、连胜连败、天赋、拍卖、掉血出局），按名次演化出环境。做法、最后一轮的结果、读数时的注意事项见 [`docs/plans/archive/route-sim.md`](../docs/plans/archive/route-sim.md)，最后一轮的完整报告是 [`docs/design/lobby-report-2026-11-29.md`](../docs/design/lobby-report-2026-11-29.md)。

卖牌按原价（角色、装备都是星级，觉醒的 3 倍），和游戏一样；最后一轮的结论是按卖 1 金币得的，没有重跑。冒险模式的对手库不再从这里导出（见下面"冒险的对手曲线"）。

三个命令（`just balance lobby <命令>`，代码在 `autochess_tools/balance/lobby.py`，一局怎么打在 `engine/py/src/lobby.rs`）：

| 命令 | 内容 |
|---|---|
| `run [--minutes N] [--seed N] [--threads N] [--out 目录] [--fresh] [--start 目录或文件 ...]` | 演化一个种子。每一轮都存盘（默认 `balance/runs/lobby/<种子>.json`，另有 `<种子>.best.json` 是占比最大的打法和各类代表），到时间或收到中断信号时跑完当前这一轮就停，再跑会接着来。`--start` 把以前留下的打法（存盘目录里的 best 文件）放进开局，只在从头来时有效 |
| `report --seed 1 2 3 [--out 目录] [--games N] > 目录/all.md` | 从存盘出报告，给几个种子就把它们的环境合在一起。只给一个种子就是那个环境自己的报告 |
| `check --change 改过的卡.json [--cards id,id] [--seed ...] [--out 目录]` | 定点检查：环境和打法都不动，只换几张卡的数据，看带这些牌的打法名次得分变多少。改过的卡是整张卡的数组（同 `balance/trial.json`）。本地两个种子约 3 分钟 |

**要测一处数值改动时**

1. 先用 `check` 在上一轮的存盘上估轻重（几分钟）。它只说明方向：打法没有重新适应。
2. 值得的话改 `data/cards.json`（规则改动先按 `engine/README.md` 的流程），再跑完整的一轮。
3. 完整的一轮照最后一轮的做法：8 个种子各跑各的，一半带着上一轮的 best 文件起步、一半从头来，各 6 小时。在集群上（`tools/` 下，先 `source ../.toolchain/env.sh`）：

   ```sh
   R=balance/runs/<名字>
   for s in 1 2 3 4; do nohup uv run --group balance python -m autochess_tools.balance.lobby run --minutes 360 \
       --seed $s --threads 18 --fresh --out $R --start balance/runs/<上一轮> > $R/$s.log 2>&1 & done
   for s in 5 6 7 8; do nohup uv run --group balance python -m autochess_tools.balance.lobby run --minutes 360 \
       --seed $s --threads 18 --fresh --out $R > $R/$s.log 2>&1 & done
   ```

   跑完出三种报告：`--seed 1 2 3 4 5 6 7 8`（合并）、`--seed 1 2 3 4` 和 `--seed 5 6 7 8`（两种开局的对照）、每个种子单独一份（看各个环境是不是同一套阵容）。时间不够时宁可减少每个种子的时间，不要减少种子数。
4. 结果取回本地的 `balance/runs/<名字>/`，集群上的删掉。

**读报告时要记住**

- 打法是写死的计划：只凑固定的一套牌，不看对手换阵容、不会临时卖牌、不会故意连败。"凑不出来""没人用"只说明演化没走通，不说明走不通。
- 演化会收拢：单个种子里总有一套阵容占到两成以上，种子之间互相交换打法时几个环境会变成同一个（所以去掉了交换）。结论要看几个独立的种子是不是一致，不看单个种子的占比。
- 各回合的出场率表里，"名次"只统计那个回合还活着的玩家，要和表头给的平均比；看一张牌强不强用"每张牌上过场的玩家"那张表（和全体的 4.5 比）。
- 日志里"新打法最好的名次得分"越接近 0.5 越收敛，六个小时大约到 0.55。

要用到按金币搜索的存盘（`balance/runs/gold/`，当过渡阵容和目标阵容的来源）和 `docs/design/economic-system.xlsx`；在服务器上跑的注意事项同上一节。

## 找摆法

`just arrange "<敌方阵容码>" "<我方的牌>" [--slots N] [--limit 50] [--threads N]`（`autochess_tools/arrange.py`）：把我方所有不同的摆法都和敌方打一遍（Rust 版），打印能赢的占多少、按打头的角色分布、能赢的摆法（按我方剩的战斗力排，最多列 `--limit` 种）；一种都赢不了时列敌方剩得最少的几种。出题（解谜关、教学关）和学摆位用。

- 口径同 [`docs/design/levels.md`](../docs/design/levels.md)：敌方是 P1、顺序不变，我方是 P2；只有赢算赢，平局单列；相同的卡互换算同一种摆法。
- 默认我方的角色、装备全都上，只换顺序、换装备装在谁身上。`--slots N`：最多上 N 个角色，角色可以不全上、装备可以不用（闯关的口径）。
- 阵容码用卡名或英文 id，觉醒牌加 `*`。我方只是列出有哪些牌，顺序和搭配无所谓；装备比角色多时，多出来的单独写一个位置、前面加 `+`：`"盾卫 / 虎人 / 虎人 / +剧毒之牙 / +狮心 / +铁剑"`。
- 不认冒险里牌上的标签和全队的加成（Rust 版不认）。
- 最多的情况（7 个角色、7 件装备全都上，2540 万种）笔记本上约 15 秒。

## 冒险的对手曲线

冒险模式每回合的对手要多强、给什么奖励、三档难度差在哪，是按真实规则打的模拟定的。方法、结论、踩过的坑见 [`docs/plans/archive/opponent-model.md`](../docs/plans/archive/opponent-model.md)。三个模块（`just balance <模块>`）：

| 模块 | 内容 |
|---|---|
| `tiers run <预算> [--slots N]` | 按价值的预算搜各档的均衡阵容（做法同按金币的搜索），每档一个文件，存在 `balance/runs/tiers/`；`tables` 算档和档之间的胜率 |
| `trial pool [对局.jsonl …]` | 做对手池：各档的均衡阵容，加上机器人打出来的阵容，每套量一个强度分 |
| `trial fit [对局.jsonl …] --curve 旧 --out 新` | 定曲线：按机器人第一次打的胜率和目标的差，挪每回合弱、强对手的强度分 |
| `trial run --runs N [--set 名=值 …]` | 按曲线打：三种打法的机器人从第 1 回合打到通关或出局，每回合一条记录。`--harder`、`--elite`、`--prize`、`--bonus`、`--share`、`--choose`、`--mix`、`--gear` 见 `--help`；`--set` 里的 `life`、`mask`、`income` 是难度和经济 |
| `trial export [--rounds]` | 导出游戏的对手库 `data/opponents.json`：回合表（`data/adventure.json`）里各难度、各回合弱强对手和精英的目标分，每个目标分、每一类取附近的（上下 0.15，不到 6 套就翻倍，同游戏里的抽法）留最多 150 套（各个来源轮着取，角色完全一样的最多 2 套），去掉重复；对手池和现在的卡牌对不上时报错。`--rounds` 先把曲线的强度分写进回合表（强对手的金币、卡包以回合表为准，不写）。之后用 `just opponents [段 …]` 按强度分的段和类别看中文的阵容，`just adventure-stats` 看游戏里的机器人打出来的胜率曲线（都是 Godot 的命令） |
| `pacing` | 一局里钱怎么花的动态规划。它高估玩家，只用来比较经济参数，不用来定曲线 |

- 定下来的对手池和曲线在 `balance/adventure/`（`pool.json`、`curve.json`），`trial` 默认读它们；`run` 只要这两个文件。
- `pool`、`fit` 还要各档的均衡阵容（`balance/runs/tiers/`，不进 git，约 60 MB）。没有了要重搜：118 档，集群上 100 多个核心要几个小时。重搜之后各档的强度分整体会漂（分只有差有意义，零点和远处的间距每次配出来不一样），曲线的目标分却是按原来的刻度定的：给池重新量分时，拿没改过牌的阵容新旧分的差（按强度分一段一段取中位数）当漂移减掉，减了多少记在池的 `drift` 里（`at` 是强度分、`by` 是那里减掉的）。
- 给对手池加阵容用 `enrich`（`just balance enrich <命令>`）：`runs 对局.jsonl …`（对局里上场的）、`vary --count N`（池里的阵容改一两处）、`theme [--only 主题,…]`（按 5 个种族、7 个体系搜）各写一份候选（`--out`）；`add 候选.json …` 量强度分、并进池、按"来源 × 强度分的格子"削薄；`show` 看各来源各强度段有多少。主题搜出来的阵容玩家针对着好打，并进去之后要挪分：用新的池跑一批带 `--shadow` 的对局（记录里有每个对手的来源 `source`），比同一格里各来源和原有阵容的首次胜率，差写成 `{来源: 强度分}`，`shift 差.json` 减掉。`theme` 和对局放集群（12 个主题各一个进程，150 核十几分钟），别的本地就行。做完 `trial export` 重新导出，再跑三档难度复核通关率。
- 卡牌数值改了强度分就不准了：重新量强度分（`trial pool`）、重新导出游戏的对手库（`trial export`）。小改动不用重定曲线。
- 试玩之后调回合表的目标分：直接改 `data/adventure.json`，再跑 `trial export` 更新对手库（测试核对每个目标分附近两类都够）。
- 一次 `run` 几百局在笔记本上几分钟（`--workers` 给一半核心，线程数的环境变量设成 1）；定曲线一轮要几千局，放集群。
- `trial run` 的规则停在 0.3.0：卡包分强弱、赢了才给，平了不扣生命，强对手的金币按 `--bonus`，不限重打；0.3.1 的奖励和结算（每回合一个卡包、没赢给 7 金币、重打的次数）还没同步，要再模拟曲线时先改。0.3.0 定曲线时的参数：`--bonus 2 --choose 3 --gear --mix 0.33 --set income=10 life=5`（中等 `life=4 mask=0.5 --harder 0.25`，困难 `life=3 mask=0.5 --harder 0.35`）。

## 数值试验

按对局阶段搜索互相克制后的均衡阵容，看每张卡的出场率和带卡得分。方法、指标的读法和踩过的坑见 [`docs/plans/archive/balance-tuning.md`](../docs/plans/archive/balance-tuning.md)，调数值的经验见 [`docs/design/balance-notes.md`](../docs/design/balance-notes.md)。

都用 `just balance <模块> [参数]` 运行（等于在 `tools/` 下 `uv run --group balance python -m autochess_tools.balance.<模块>`）：

| 模块 | 内容 |
|---|---|
| `run <名字>` | 六个阶段各开一个进程同时搜索。结果在 `tools/balance/runs/<名字>/`：`report.md`、各阶段的报告和进度日志、`pools/`（这次的阵容） |
| `stage <阶段>` | 只搜一个阶段，报告打印到终端 |
| `check --cards id,id` | 复核一张卡是不是真的弱：把它挂到均衡里每套阵容的每个位置上再搜 |
| `compare <新报告> [旧报告]` | 汇总一份报告，或者列出两份报告之间每张卡的变化 |
| `trend <输出.html> <说明> <报告>` | 把报告做成一页趋势图：每张卡各阶段的出场率和带卡得分 |
| `sheet read/write` | 试验表（Excel）和"改过的卡"之间互转 |

数据在 `tools/balance/`：

- `trial.json`：试验数值里和正式数据不同的卡（整张卡的数组）。搜索默认用它；想测别的改动，另写一份用 `--change` 指定。上一轮的候选数值已经写进正式数据，现在是 `[]`。
- `pools/`：上一轮留下的阵容，作为搜索的起点。
- `adventure/`：冒险模式定下来的对手池和曲线（见"冒险的对手曲线"）。
- `runs/`：每一轮的结果，不进 git。

**一轮的流程**

1. `just balance sheet write <试验表.xlsx>` 按正式数据现生成一张试验表（不进 git），设计者在上面改。
2. `just balance sheet read <试验表.xlsx> balance/trial.json`：读回改动，特殊技能按"数据"列算。先核对它列出的差别；设计者只改了文字的特殊技能，要在数据列里补上对应的数据（新效果要先按改规则的流程实现，见 `engine/README.md`）。改的卡多时，也可以把"文字 → 数据"写成一份对照表（`{卡 id: {"text": 文字, "special": 数据}}`），作为第三个参数传进去：文字和对照表一致的按对照表的数据算，不一致的会提示。
3. `just balance run <名字> --warm balance/pools balance/runs/<上一轮>/pools ...`：起点写上最近三四轮的阵容目录。
4. `just balance compare balance/runs/<名字>/report.md balance/runs/<上一轮>/report.md --changed 5`：看哪些卡变了。
5. 出场率很低、带卡得分又明显低于 0.5 的卡，下结论之前用 `check` 复核；带 `--save` 存下找到的阵容，把那个目录加进下一次的 `--warm` 重跑，才是这些卡真实的出场率。
6. 一轮定下来后，把 `runs/<名字>/pools/` 复制成 `balance/pools/`。

**在哪里跑**

- 时间几乎都花在模拟上，只吃 CPU，核心越多越快。12 核的笔记本上开局、前期各十几秒，后三个阶段要几分钟到十几分钟；192 核的服务器上六个阶段一共 2–5 分钟。
- `run` 默认把核心平分给各个阶段（`--threads` 可以改）。只想跑几个阶段用 `--stages`。
- 在别的机器上跑：把仓库拷过去（`engine/`、`tools/`、`data/`、`i18n/`），装好 Rust 和 uv，在 `tools/` 下 `uv sync --all-groups`，之后命令相同。没有 `just` 就直接用上面那条 `uv run` 命令。
- 用 rsync 同步代码时不要保留修改时间（`rsync -rlzc`）：Rust 源码的时间比上次编译早的话，Python 绑定不会重新编译。
- 一台机器上同时起很多个搜索进程（按档搜索一档一个）时，先设 `OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1`：求均衡用 numpy，不设的话每个进程各起几十个线程，负载是核心数的十几倍。到时间、收到中断信号都是跑完当前这一轮才停，要马上停用 `kill -9`（每轮都存盘，不丢）。
- 远程连接不稳定时，用 `nohup` 在后台跑，再隔一会儿看 `runs/<名字>/` 下的日志；`report.md` 出现就是跑完了。

**按正式数据搜索**：`trial.json` 是空的时候默认就是；有候选数值时，`stage` 加 `--official`（`run`、`check` 用 `--change` 指向一个内容是 `[]` 的文件）。规则只有一套，候选数值和正式数据只是卡不同。

**对拍候选数值**：`just diff-sim 1000000 --cards balance/trial.json`，随机对局从套用候选数值之后的卡里抽，Godot 版和 Rust 版逐场比较。
