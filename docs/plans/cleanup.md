# 系统性的审查和清理

> 状态：已确认，issue #85。排在界面的小优化（#83）之后、"调一轮"之前。

## 1 要做成什么

几个月里一轮一轮加功能，代码和文档都留下了痕迹。这一轮不加功能，把它们理一遍：

- 代码：删掉死代码，重复的写法收成一处，过大的文件按职责拆开，后来变别扭的实现换成合适的写法。
- 文档：按理念、规则、来由三层整理清楚（第 5 节），活文档和现在的实现对齐，流水账收短，做完的计划归档。

**行为不变**是底线：玩家看到的、存档和对局记录的格式、战斗结算、`run-demo` 和 `adventure-stats` 的输出都和清理之前一样。会改变行为或格式的只有第 4.3 节定下来的那几条。

审查是只读做的（四块：核心逻辑、界面、测试和工具、文档），下面每一条都有出处，开发时以代码为准再核一遍。

## 2 审查的结论

- 死代码很少，垃圾文件没有：没有没人引用的场景、脚本、资源、用例文件，没有孤立的 `.uid`、`.import`。
- 主要的空间在三处：重复的小工具和界面写法；测试的入口和截图脚本各自是一个两千行上下的大文件；文档里一批过时的说法和把计划当规则引用的地方。
- `battle_sim.gd`（规则的基准实现，和 Rust 版逐函数对应）没有死代码，结构不动。

## 3 直接做的（行为不变，风险低）

### 3.1 核心逻辑和命令行（`scripts/core/`、`cli/`）

死代码：

- `RunState.interest_gap`、`RunRecord.mixed`：只有测试在用，删掉，连同测试里的断言（`mixed` 的两处产品代码本来就直接比指纹的个数）。
- `RunState.lose`、`replace` 两个公开的入口：产品代码走的是 `_lose`、`_replace`，只有测试在调。删掉入口，测试改调里面那两个；文件开头"走 gain、lose、replace 三个入口"的说明跟着改。
- 全队的加成条目里写了没人读的 `talent` 键；`RunRecord._add` 里走不到的提前返回；`_aim` 里多余的 `at[0] == SHOP`；`AdventureRun.save_point` 只包了一层 `_save`。
- 认旧格式对局记录的分支和默认值（见 4.3 的 B6）。

重复的写法：

- "JSON 的整数变回整数"六处（`RunState`、`RunRecord`、`ItemDB`、`TalentDB` 各一份 `_ints`，`CardDB._int`，`CardTags` 内联）收成一个；`from_dict` 里手工的 `int()` 改用它。
- "先写 `.tmp` 再改名"和"读 JSON 并核对版本"在 `RunSave`、`SaveData`、`RunRecord` 各写一遍，抽一个小的文件工具。
- 随机数存成 `{seed, state}` 再读回五处，收成两个小函数。
- `_would_merge` 和 `_triple` 共用"能参与合成的普通角色"的判断；`targets` 和 `_event_aimable` 共用"所有可能的目标位置"。
- `adventure.json` 现在每次用都整个重新解析（读档检查、能不能接着打、每条卡包效果的校验都会走到），像别的数据一样缓存；`adventure_stats.gd` 手工拼设定的那一段改回用 `RunConfig.for_adventure`。
- 星级"一个数或 [最低, 最高]"的校验、卡牌条件的校验各两遍，合到 `CardPool` 旁边；对手的档的算法两遍；战斗记录的字典造两遍。
- 命令行：胜平负和结束方式的中文、读路径参数、打印一个回合、"效果牌或卡牌的名字"在 `run_build`、`run_record`、`run_demo` 里各写两三遍，收成一个共用的小脚本；`levels.gd` 的 `describe_team` 换成 `LineupCode.write`。

凡是动到抽取的地方（对手的档、卡包的抽取、重铸的过滤），随机数的调用顺序不能变，用 `run-demo` 的输出逐字对比来确认。

别扭的小处：

- `next_quality` 的校验收范围和骰子，实现只能用整数：校验改成只收整数。
- `RunRecord.begin` 的四个位置参数：`from`、`debug` 改成调用的地方直接写文件头（构造对局已经这么做）。
- `CardDB` 的报错固定写"cards.json"，觉醒牌、衍生卡的问题也报成它：按实际的文件写。

注释：天赋来源的字段写成 `from`（实际是 `source`）；"以后天赋改它""以后的特殊事件也用""以后的卡包"这类已经是现状的说法约十处；`RunState` 开头待选的牌"两种……第三种……第四种"重写成四种的列表。

### 3.2 界面（`scenes/`）

死代码：`CardFace.is_item`、两个没用的 `GOLD` 常量、`record_page` 里没人读的 `stats` 标记、`EventLayer.close` 和基类一样的重写、`build.gd` 里两个分支相同的三元、`dashed_rect` 从没人传的 `dash` 参数。

重复的写法：

- 金色 `Color("ffd98a")` 抄了 27 份常量，另有二十来处字面量；字体各自 preload，而且同名不同字（`SERIF` 在不同文件里指三种字体）。新建 `components/ui/ui_style.gd`（`UiStyle`）放颜色和字体，名字和文件一一对应。逐文件核对原来指的是哪个，显示不变。
- "点框外关闭"的 `_gui_input` 一字不差九份：`Modal` 加一个 `close_on_outside`。
- 金色大标题八份：统一成 `UiLabel.title`（现成的是 `RecordList.title_label`）。
- 小按钮的搭法九处：`UiButton.make`。各处现在有没有设点击范围、焦点照原样，不顺手改。
- 一行字居中画三份、画菱形五份、"标题 + 数值"两份、"天赋一行（徽章 + 说明）"四份、`TranslationServer.translate` 的包装各写各的：各收成一个。
- `CardDetail.shake` 被十二处当通用的"抖一下"、`CardPicker.SearchBox` 被调试的面板借用、`EconPanel.centered` 被三处借用：挪到公共的地方。
- `RunPlaque` 被六个文件借静态函数：天赋的小牌子（`talent_tip`、`point_left`，连同 `record_page` 里弹出的定位）挪成 `components/talent/talent_tip.gd`；回合的图标、生命的心这些挪成 `adventure/run_look.gd`。

小处：

- `build.gd` 加 `class_name`，`BuildBoard.page`、`DebugConsole.page` 标上类型，拼错的调用在解析时就报。
- `DebugConsole` 里五处局部变量 `target` 遮住了成员 `target`（代打到第几回合），改名。
- `ItemChooser` 里调试专用的目录函数（牌、效果牌、天赋、事件的条目和筛选）挪进 `DebugConsole`。
- `FoeRow`、`PendingPanel` 用标记 `"key"` 做"变了才重画"，测试要伸手清它才能强制重画：挪进组件自己。
- 行内的 `a if touch else b` 挪成同文件的 `{false: a, true: b}` 常量（现有的写法，不另起一套）。

注释：`coin.gd` 提到不存在的 `price_label`、`unit_portrait.gd` 说 `small` 的用处、`build.gd` 的布局变量、`drag_layer.gd` 说的 `_input` 在哪，共五六处。

### 3.3 测试和截图

- `tests/run_tests.gd`（2482 行）名义上是入口，自己放了约 2380 行测试。纯搬家，调用顺序和失败信息的前缀不变，入口只留约 100 行调度：

  | 去处 | 内容 | 约行数 |
  |---|---|---|
  | `data_tests.gd` | 数据检查、卡名、觉醒牌、字体覆盖 | 135 |
  | `lineup_code_tests.gd` | 阵容码 | 80 |
  | `battle_tests.gd` | 战斗用例、规则的单元测试 | 250 |
  | `card_text_tests.gd` | 卡面文字 | 100 |
  | `replay_tests.gd` | 回放检查 | 150 |
  | `save_tests.gd` | 存档 | 75 |
  | `smoke_tests.gd` | 冒烟的主流程，只串流程 | 170 |
  | `sandbox_page_tests.gd` | 科研模式、齿轮菜单 | 380 |
  | `level_page_tests.gd` | 关卡选择、闯关布阵 | 330 |
  | `book_page_tests.gd` | 图鉴、细看、快看 | 190 |
  | `safe_area_tests.gd` | 手机的安全区和点击范围（闭包改成成员函数） | 350 |

- 页面测试共用的基类 `tests/page_harness.gd`：四份 `_fail`、十三处手搓的鼠标点击、两份拖动、取亮着的区域、开一局进备战页面的四种写法，还有现在挂在入口上被页面测试借用的那些（`solo_box`、`tap_unit` 等）。页面测试的入口统一叫 `run_all`。
- 逻辑测试共用的基类 `tests/run_harness.gd`：现在靠一条继承链（`run_state_tests` ← `adventure_tests` ← `talent_tests` ← …）共享辅助，两条分支之间拿不到对方的就各抄一遍（`_values`、`_clean`、换记录目录再换回、摆场上、摆待选的牌、商店摆牌、机器人打一局）。先把基础那一层抽出来、重复的并掉，链条本身留着；失败信息的前缀按文件区分（现在全是 `[run]`）。
- `tests/tools/capture.gd`（1769 行）拆成入口加六个文件（卡牌一览、各页面、商店、冒险、事件、对局记录和调试），`SHOTS` 的分支改成一张表。`SHOTS=polish`（#83 专用）有长期价值的几张并进常规的组，其余删掉。重复的搭场景代码用 `page_harness` 的。拆完 PC、手机各全量截一次，张数和清理之前对得上。
- 小处：两个没用的 Python 常量（`art/adventure.py` 的 `ART_CENTER`、`art/fx.py` 的 `ROTATED`）、Rust 绑定里没人调的 `Prices.cached()`、一行的包装 `_remove_test_files`、错位和过时的注释（`run_tests.gd` 的文件头、`justfile` 里 `test` 和 `shots` 的说明）。

### 3.4 文档里要改的具体的地方

整理的做法在第 5 节，这里是审查查出来的清单。

和实现不符的：

- 财富"游戏里只有特效、金币待实现"四处（`battle-rules.md` 两处、`decisions.md`、`roadmap.md`）：冒险里结算时已经给金币。`battle-rules.md` 第 9 节写成没有待实现项，`AGENTS.md` 里两处"待实现项见……"去掉。
- `battle-rules.md`：`BattleSim.VERSION` 写的是 11，实际 12；"冒险里平局怎么结算到时再定"已经定了。
- `decisions.md` 被后来的决定改过、还留着旧说法的：数据文件是九个不是八个；卡面的紫色（现在所有和印的不一样的数都标紫）；左上角的返回在哪些页面；设置项（多了开发模式和版本号）；"重来"是两种；选天赋的方式"还没做"；线下对战和多人模式的用词。
- `game-design.md`"现在能玩的是备战页面和一个临时对手"；`lineup-code.md`"只挂在科研模式"（结算页也有），补上衍生卡和"阵容码不含加成"。
- `engine/README.md` 提到不存在的 `CardDB._check`，没列 `economy.rs`，没写 Rust 版不认加成的标签。
- 测试"约 25 秒"实测 43 秒（`AGENTS.md`、`tests/README.md`）。

缺的、放错的：

- `AGENTS.md` 的翻译 key 漏了 `item.`、`item_desc.`、`talent_desc.`、`talent_category.`、`tag.` 等前缀；"命令"漏了 `gen-random`、`levels`。
- `data/README.md` 里 `cards.json` 的字段表落在了 `awakened.json` 一节下面；`tools/README.md` 的模块表漏了 `talents.py`、`workbook.py`，`just talents`、`just workbook` 的说明放错了小节；`art-direction.md` 有三条选天赋弹窗的内容缩进在事件的图标下面。
- `docs/README.md`："还在用的"十二份计划里八份已经做完；两份的状态还是"开发中""已确认"。

流水账收短：

- `AGENTS.md`"做到哪了"（一条约两千字）只留三句：做完的大块（名词列表，不带 PR 号和过程）、现在在哪、去哪看细节。"对局状态"那一条（约一千五百字）拆成每个类一行。"可用"按模式分条，交互细节不重复界面规范里已有的。
- `PROCESS.md`"已完成"压成一张表（阶段、一句话、计划、issue 和 PR），每个 PR 的多层步骤删掉（各计划的执行记录里有）；"留着的问题"保留；过时的待办照路线图重写。
- `roadmap.md`"已完成"的表停在很早以前，和 `PROCESS.md` 重复：删掉，只指过去；"阶段 5"的五步表和"接下来的安排"合并。
- `tests/README.md` 里几个上千字的单元格（每个 PR 往后接的流水账）改成每个测试文件一小节，只写覆盖哪些方面。
- `save-data.md` 的 `run.player` 一格约九百字，拆成子表。

## 4 定下来的（用户确认过）

### 4.1 两条总的原则

- **不留兼容的壳**：拆文件、挪函数、改名之后，直接改调用的地方和测试，不留转发的函数、同名的访问。
- **为以后预留但没用上的口子去掉**；路线图上确实要用的（天赋数据的 `multi`）留着。

### 4.2 结构上的改动（行为不变）

| # | 事项 | 做法 |
|---|---|---|
| A1 | `build.gd`"现在在等什么" | 天赋 → 事件 → 没选对手 → 能开战，这条优先级现在在五个地方各判一遍，`talent_open` 和 `event_open` 逐字相同。加一个 `_waiting()`，按钮的字、点击、自动打开都从它分支；以后再加一种待处理的东西只改这一处 |
| A2 | `build.gd`（997 行）拆 | 布局和画法约 300 行搬成 `ShopFrame`（商店底板和细栏）、`BattleColumn`（战斗区那一列）；天赋和事件的流程约 115 行在 A1 之后搬出去。测试、截图按新的位置找，不留同名的访问 |
| A3 | `TalentLayer`、`EventLayer` 抽基类 | 约 60 行相同（标题、收起、齿轮、压暗、布局的前半）。抽 `FoldLayer`，两个子类只剩卡的摆法和动画 |
| A4 | 点选目标收成一条路 | `BuildBoard.picking` 一个变量三种类型，效果牌和事件各走一条路；`DragLayer` 一个类管拖动和点选两种模式，靠"这个 id 是不是事件"猜图标。统一成一个入口（调用的地方给图标），点选拆成单独的一层 |
| A5 | 卡牌"从哪来"从标记改成字段 | `BuildBoard` 用 `set_meta` 记 `shop`、`pending`、`offer`、`near`、`bought` 等约 40 处，改成 `card.gd` 上有类型的字段；测试和截图跟着改 |
| A6 | 战斗的阵容只走一条路 | `global_var` 的四个并列数组和 `options.lineups` 传的是同一场战斗。统一成 `options`（阵容、来自哪一关），`global_var` 只留"是不是手机"。放在界面那个 PR 的最后 |
| A7 | `run_state.gd`（1805 行）拆 | 方法被页面直接调、也被对局记录按名字调，主体不拆。存和读（约 155 行）拆成 `run_state_codec.gd`，调用的地方改成直接调它 |
| A8 | `talent_engine.gd`（1013 行）按"效果"和"天赋"两层拆 | 它实际是三家共用的效果引擎（天赋、事件、效果牌），以后的挑战条件、解锁的"条件 → 奖励"多半还要用。拆成：效果（"做什么"的登记表和执行、对着一张牌做的、数量和给牌，接收明确的上下文）、`TalentEngine`（只管天赋自己的：什么时候触发、计数、拿到时）、全队的加成。事件、效果牌直接调效果那一层，不再造假的天赋项（原来的 A9 并在这里）。**先搬一个函数验证** Godot 里跨类引用放函数的登记表行不行；不行就停下来报告，改成只在文件内部理清 |
| A10 | `card_face.gd` 的静态部分 | 纹理和背景的静态函数约 90 行挪成 `CardArt`（取卡图的唯一入口，以后的皮肤接在这里）；主体不拆 |

不拆的：`battle_manager.gd`（一条按事件日志回放的线）、`card_detail.gd` 的主体、`lobby.py`（整局模拟已经定版）。旧的命名（`load_card`、`global_var`、战斗的根节点叫 `main` 等）不改。

### 4.3 会改变行为或格式的

| # | 事项 | 定下来的 |
|---|---|---|
| B1 | "点一下"的位移阈值（现在 12、14、16 三种） | 收成一个，统一成 12 |
| B2 | `Modal` 的 `pause_below`（九处调用没有一处打开） | 删 |
| B6 | 读旧格式的对局记录 | 只读当前格式（`RunRecord.FORMAT`）。别的格式在列表里只显示一行（时间、"来自旧版本"），不能点开，可以删除。`lineup_of` 认旧格式的分支、各处"这个字段没有就当默认值"的写法去掉。`decisions.md`、`save-data.md` 写上这条 |
| B3–B5 | 存档里的"第几次打这个对手"（界面没用）、待选的牌四种来源各用不同的键、每个玩家存一份没人改的经济规则 | 这一轮不动（都要升存档的版本）。记进 `PROCESS.md`"留着的问题"，写明**下次升 `RunState.VERSION` 时一起去掉、统一**；经济规则那一处的注释现在就改对 |

### 4.4 留还是删

- `just experiment` 和唯一的实验脚本：整套删（命令、脚本、三处文档里的说明）。
- `.github/workflows/test.yml`：留着（CI 是在 GitHub 上手动停用的）。
- 效果牌按种类在三处各写一遍分支（现在四种）：这一轮不动，记进"留着的问题"：再加种类时改成登记表。

## 5 文档的整理

这一轮是一个大阶段的里程碑，文档要整理到清楚、好用。现在的问题不在单篇，在于同一类内容散在好几处、冒险的规则没有一份活文档、两处都说自己"为准"。

### 5.1 三层的分工

| 层 | 回答什么 | 文档 |
|---|---|---|
| 理念 | 为什么这么设计 | `design/game-design.md`（总纲） |
| 规则 | 现在的规则是什么 | `design/battle-rules.md`（战斗）、`design/adventure.md`（冒险，新写）、`design/economy.md`、`design/awakening.md`、`design/lineup-code.md`、`design/save-data.md` |
| 来由 | 哪天定了什么、为什么 | `decisions.md` |

另有两类：界面（`design/art-direction.md` 美术、`design/ui.md` 界面和交互）、数据的字段（`data/README.md`）。实现的细节在代码的注释里。

**规则以设计文档为准，来由看决策记录**：`AGENTS.md` 里"已拍板的事项以 `decisions.md` 为准"改成这一句。

### 5.2 各份怎么改

- **`design/adventure.md`（新写）**：冒险的现行规则，按玩家看到的写：一局的结构、经济和商店（指向 `economy.md`）、对手、卡包和效果牌、天赋（怎么摆、品质、额外的天赋）、加成的标签、特殊事件、生命、存档点和重来、对局记录、难度。来源是 `adventure-mode.md`（讨论稿，规则、分步、风险、没定的混在一起，多处是将来时）、三份做完的计划（标签、效果牌、事件）、`data/README.md` 里夹着的规则、`RunState` 开头的注释。只写现行的；还没做的（三档难度、遮挡、挑战）不写进规则，留在路线图。字段留在 `data/README.md`，那里夹着的规则改成指向这一份。
- **`design/game-design.md`（总纲）**：前五节（概述、大毒盾、种族定位、平衡原则、卡牌与装备）保留。补一节冒险的设计理念：为什么两个对手选一个、为什么能重来、天赋要解决什么（5★ 装备集中、没人用的牌、存钱走不通）、事件和效果牌的定位、觉醒的定位；来源是 `adventure-mode.md` 第 7 节"排除掉的方案和原因"和决策记录。第 7 节"布阵交互"挪到 `design/ui.md`；第 3 节里某次数值校正的百分比改成指向报告；第 6 节的模式表按现状重写。
- **`decisions.md`**：每条只留"定了什么、为什么"一两句，具体的规则指向设计文档，不重复规则的正文；被后来的决定改过的九条按现状改写；补上这一轮定的（规则以设计文档为准、对局记录只读当前格式）。
- **`design/art-direction.md` 拆成两份**：`art-direction.md` 留美术（风格、控件、卡牌、紧凑模式、素材生成）；新的 `design/ui.md` 放界面和交互（现在的第 5 节各页面的规格，统一的查看、拖放、菜单和返回的规则）。总纲第 7 节、`interaction-unify.md`、`shop-build-ui.md`、`adventure-mvp-ui.md` 里的现行规则并进 `ui.md`，**并的时候对着代码逐条核实**，对不上的列出来问；并完这三份计划归档。
- **`design/economy.md`**：第 3、4 节"现在的结论""还没有做的"是进度，挪到 `PROCESS.md` 或删掉。
- **`design/battle-rules.md`**：结构不动，只改第 3.4 节列的几处过时的。
- **`AGENTS.md`、`PROCESS.md`、`roadmap.md`、`tests/README.md`、`save-data.md`**：按 3.4 收短、对齐。

### 5.3 计划归档

33 份计划加上这一份，做完的全部挪进 `docs/plans/archive/`；`docs/plans/` 下只留进行中的和还没做的。挪的时候：

- 活文档和代码注释里指着计划的路径约 290 处。代码注释里把计划的章节当规则出处的，改成指向活文档（`adventure.md`、`ui.md`、`battle-rules.md`）；纯属"这段是哪个计划做的"的说明直接删掉（查 git 历史）；别的改成新路径。
- 被挪的计划里指向 `../design/` 的相对链接约 40 处多加一层。计划的正文不改。
- `docs/README.md` 的索引重写：设计文档（按 5.1 的三层）、进行中的计划、存档。

## 6 不做的

- 不加功能，不改数值，不改战斗规则；`BattleSim` 和 Rust 版的结构不动。
- 4.3 里 B3–B5 三处要升存档版本的。
- 存档的报告、接手调查、做完的计划的正文不改（只挪位置、改相对链接）。

## 7 怎么做

一个 issue，四个 PR，一个合了再开下一个：

| PR | 谁 | 内容 | 验证的重点 |
|---|---|---|---|
| 1 核心逻辑和命令行 | Opus | 3.1，A7、A8，B6 | `run-demo`、`adventure-stats` 的输出逐字相同；当前格式的对局记录和存档照样读、照样重演；`just diff-sim` 零差异 |
| 2 界面 | Opus | 3.2，A1–A6、A10，B1、B2 | PC、手机全量截图和清理之前逐张对比（像素相同，或说明哪里不同、为什么）；页面的冒烟检查；用户试玩 |
| 3 测试和工具 | Opus | 3.3，`just experiment` 整套删 | 测试的组数、每组检查的条数和清理之前一样；截图的张数一样 |
| 4 文档 | 起草和核实分开 | 5 整节，3.4 | 文档里的相对链接都指得到；代码注释里的文档路径都存在 |

PR 4 的分工：`design/adventure.md` 和总纲里冒险的设计理念是设计内容，由写计划的这一边起草、和用户讨论定稿（在 PR 1–3 进行的同时做，直接进 main，只新增和改这两份，不碰别的）；Opus 做其余的：对着代码核实这两份、`ui.md` 的拆分和并入、决策记录、流水账、归档和路径。

每个 PR 里一类一个提交（死代码、一种重复、一处结构），每个提交之后 `just test` 通过。每个 PR 开工前先存一份基准：`run-demo` 几个种子的输出、`adventure-stats` 的输出、全量截图、测试每组的条数。

开发中发现清单以外的同类问题：小的顺手做并在汇报里列出；会改行为或格式的停下来问。

## 8 验收

- `just test`、`just tools-check`、`just rs-check` 通过；退出时的泄漏不超过现在（2 个对象）。
- 第 7 节各 PR 的验证重点。
- `RunState.VERSION`、`RunRecord.FORMAT`、`RunSave.VERSION`、`BattleSim.VERSION` 都不变。
- 清理之前存的一份对局记录（当前格式）、一份存档，清理之后读得出、重演对得上。
- 全仓库没有只为转发留着的函数。
- 行数：`run_tests.gd`、`capture.gd` 各到两百行以内；`build.gd` 到七百行上下；`run_state.gd` 到一千六百行上下。
- 文档：冒险的规则只在 `adventure.md` 一处；`docs/plans/` 下只剩进行中和没做的。

## 执行记录 · PR 1（核心逻辑和命令行，分支 `cleanup-core`）

范围：3.1 全部，A7、A8，B6。每一类一个提交（19 个），每个提交之后测试通过、8 份演示和清理之前逐字相同。

### 做了什么

| 提交 | 内容 |
|---|---|
| 死代码 | `RunState.interest_gap`、`RunRecord.mixed`；`RunState.lose`、`replace` 两个入口（测试改调 `_lose`、`_replace`）；改数的条目里没人读的 `talent` 键、`RunRecord._add` 走不到的提前返回、`_aim` 多余的 `SHOP`；`AdventureRun.save_point` |
| JSON 的整数 | 七份（六处加测试入口的 `_json_ints`）收成 `JsonIO.ints`；`from_dict` 里手工的 `int()` 改用它 |
| 写文件、读 JSON | `JsonIO.write`（先写 `.tmp` 再改名，存档的带 `.bak`）、`JsonIO.parse`、`JsonIO.read_versioned`，`RunSave`、`SaveData`、`RunRecord` 共用 |
| 随机数的存读 | `JsonIO.save_rng`、`load_rng`（`RunState`、`AdventureRun` 两个、`CardPool`） |
| 合成、目标位置 | `RunState._mergeable`（`_would_merge`、`_triple`）、`_places`（`targets`、`_event_aimable`、`swapping_at`） |
| `adventure.json` | 读一次缓存（整数已经变回整数），`load_adventure` 给副本；`adventure_stats` 改回 `RunConfig.for_adventure` |
| 校验 | `CardPool.star_ok`、`filter_problems`（`ItemDB`、`EventDB`、效果的给牌各用一遍的） |
| 对手的档 | `AdventureRun._foe_tier`、`_tier_bounds`（`_draw_foes`、`_draw_elite`） |
| 战斗记录 | `RunRecord._fight_of`（边打边记、重演核对） |
| 命令行 | `cli/common.gd`：胜平负和结束方式、读文件的参数、对手是哪一种、名字；`levels.gd` 的阵容用 `LineupCode.write` |
| 别扭的小处 | `next_quality` 只收整数；`RunRecord.begin` 的 `from`、`debug` 改成文件头的几项；`CardDB` 的报错按实际的文件写 |
| 注释 | 天赋的来源 `source`；已经是现状的"以后……"；待选的牌四种的列表；按玩家存的经济规则（没有东西改它） |
| A7 | `RunStateCodec`（`run_state_codec.gd`）：`to_dict`、`from_dict`、`unknown`；格式的版本还是 `RunState.VERSION` |
| A8 | 先在 Godot 4.7 里验证：新类里放函数的登记表互相引用（三个类的 `static var` 引用对方的函数、读对方的登记表），全部测试通过、演示逐字相同，才照计划拆 |
| B6 | 对局记录只读当前格式；列表里别的格式的一行；去掉认旧格式的分支和默认值 |
| 顺手做的 | `LineupCode._name`（只转发）；`RunConfig.for_saved`（按存档、记录里的种子和难度现读设定，四处） |

### A8 拆成的三个类

- `RunEffects`（`run_effects.gd`）：天赋、事件、效果牌共用的"做什么"。一次性的 `run(state, e, ctx)`，`ctx` 是 `RunEffects.Context`：`kind`（`talent`、`event`）、`source`（天赋或事件的 id）、`stage`（第几次天赋）、`event`（因为哪件事）、`talent`（天赋自己的那一项，记住的牌、存入的金币；不是天赋做的是 `{}`）。对着一张牌做的 `aim`、`act`，写法的校验 `run_problems`、`act_problems`、`amount_ok`，数量和给牌。
- `TalentEngine`：只管天赋自己的：`WHENS`、触发和计数（`react`、`_triggers`、`_fire`）、拿到时（`take`）、一直生效的 `PASSIVES`（改数、金币的下限、不能做的操作、全队的加成有哪几条）和 `rebuild`、能不能摆出（`offerable`、`random_fits`）、天赋效果的写法（`problems`）。触发时把天赋自己的那一项装进 `Context` 交给 `RunEffects`。
- `TeamBonus`（`team_bonus.gd`）：全队的加成：`UNIT_FILTERS`、`NEEDS`、按阵容现算的标签 `tags`，"给谁"、按档取标签也给 `RunEffects` 的打标签和按场上数量算的数量用。
- 事件直接调效果那一层（`RunState._event_effects` 给每条效果造一个 `event` 的上下文），不再造假的天赋项。

### 自己定的

- 新类的名字：`JsonIO`、`RunStateCodec`、`RunEffects`（和 `RunEffects.Context`）、`TeamBonus`，命令行的 `cli/common.gd`（preload 进来用）。
- 一直生效的"做什么"留在 `TalentEngine`（只有天赋有"一直生效"），一次性的和对着一张牌做的在 `RunEffects`。`TalentEngine.DEFAULTS` 是 `RunEffects.DEFAULTS` 加上时机的 `after`，说明的占位符照旧按它填。
- `RunRecord.begin` 的文件头：照计划写成"调用的地方直接写文件头"会有一个漏洞：`begin` 里马上写一次 `current.json`，调用的地方事后再写 `from`，接出来之后什么都不做就退出时，读档接着记的记录里没有 `from`。所以改成 `begin(一局, 写不写, 文件头的几项)`，写之前并进去；`RunBuild` 的 `built`、`debug` 也这样给。
- 清单里"全队的加成条目里没人读的 `talent` 键"实际在改数的条目（`modifiers`）里；全队的加成的 `talent` 有人读（标签的来源），留着。
- B6：正在打的一局（`current.json`）是别的格式时，开新的一局照样把它写成放弃的文件（列表里是"来自旧版本"的一行，能删），不删掉；`just run-record` 读到别的格式时说是第几个格式。
- 两处输出跟着变了：`just run-record` 的精英回合原来写"选了强的"，现在是"选了精英的"（同 `run-build`、`run-demo` 列对手时）；别的格式的记录只打一句"来自旧版本（记录格式 N，现在是 5）"。演示里选定精英时写"选定强的对手"没改（演示的输出要逐字相同）。
- `CardPool.filter_problems` 顺带查条件里的 `star`（现在的数据都对）。
- 测试：随机操作里的拿走、原地换改成先挑能做的（位置上有认得的牌、类型对得上）再调 `_lose`、`_replace`；只测公开入口的检查的几条（空位置、认不出的牌、角色换成装备）跟着入口删掉；"写错的认得出来"加一条 `next_quality` 写成范围的；B6 加了别的格式读不出来、列表里那一行的检查。

### 没做的和原因

- "打印一个回合"没有整个收成一个：`run-build` 每回合一行、`run-record` 每回合一段，打印的内容本来就不同；共用的是里面的几块（胜平负、结束方式、对手是哪一种、名字）。
- 只转发的函数：核心和命令行里只剩几个有自己的意思的（`AdventureRun.begin` 是"进入第 1 回合"，`RunState.total_copies` 是界面问的数，`RunRecord._adventure` 带类型，`_now`），留着；`scenes/`、`tests/` 里的（`EventLayer.close`、`_remove_test_files` 等）在 PR 2、3 的清单里。
- B3–B5 照计划没动，记进 `PROCESS.md`"留着的问题"（下次升 `RunState.VERSION` 时一起改）；效果牌的种类改成登记表也记在那里。

### 行数

| 文件 | 之前 | 之后 |
|---|---|---|
| `run_state.gd` | 1805 | 1628（存和读拆出去的 `run_state_codec.gd` 134） |
| `talent_engine.gd` | 1013 | 244（`run_effects.gd` 614，`team_bonus.gd` 197） |
| `run_record.gd` | 614 | 593 |
| `adventure_run.gd` | 659 | 658 |
| `item_db.gd`、`talent_db.gd`、`run_save.gd`、`save_data.gd` | 101、154、102、89 | 83、140、88、73 |
| `card_pool.gd`、`run_config.gd` | 147、98 | 161、107（校验、缓存、`for_saved` 搬进来） |
| `json_io.gd`、`cli/common.gd` | — | 61、26 |
| `run_demo.gd`、`run_record.gd`（命令行）、`adventure_stats.gd` | 249、107、108 | 244、103、98 |

### 验证

- 基准在仓库外（`../基准/issue-85/`）：`run-demo` 种子 1–5、123、"1 20 strong"、"3 12" 八份，`adventure-stats 200`，构造的两份对局记录、玩家的五份记录、`run.json`、`current.json`，测试的汇总。
- 演示八份逐字相同；统计除了用时那一行逐字相同；构造对局的输出相同；当前格式的记录、`current.json` 重演都对上，`run-record` 的输出除了上面说的精英那一行相同；`run.json` 读得出、读回来再写和文件里的一样。
- 测试每一组的组数、条数（汇总行）和清理之前一样；`just tools-check`、`just rs-check` 通过；退出时的泄漏还是 2 个对象（加 1 个 CanvasItem 的 RID），和清理之前一样；`just diff-sim` 一百万场零差异。
- 每个提交之后还跑了一遍：所有脚本都能加载（截图、命令行这些测试不跑的也编译一遍）。
