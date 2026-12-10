# 系统性的审查和清理

> 状态：讨论稿，等用户确认。排在界面的小优化（#83）之后、"调一轮"之前。

## 1 要做成什么

几个月里一轮一轮加功能，代码和文档都留下了痕迹。这一轮不加功能，把它们理一遍：

- 代码：删掉死代码，重复的写法收成一处，过大的文件按职责拆开，后来变别扭的实现换成合适的写法。
- 文档：活文档和现在的实现对齐，`AGENTS.md`、`PROCESS.md` 的流水账收短，做完的计划归档。

**行为不变**是底线：玩家看到的、存档和对局记录的格式、战斗结算、`run-demo` 和 `adventure-stats` 的输出都和清理之前一样。会改变行为或格式的，放在第 4 节由用户逐条定。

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

### 3.4 文档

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

## 4 要用户定的

每条给了我的建议。"做"的进这一轮，"不做"的记进 `PROCESS.md` 的"留着的问题"。

### 4.1 结构上的改动（行为不变，风险中）

| # | 事项 | 说明 | 建议 |
|---|---|---|---|
| A1 | `build.gd`"现在在等什么" | 天赋 → 事件 → 没选对手 → 能开战，这条优先级在五个地方各判一遍；`talent_open` 和 `event_open` 逐字相同。加一个 `_waiting()`，按钮的字、点击、自动打开都从它分支 | 做 |
| A2 | `build.gd`（997 行）拆 | 布局和画法约 300 行搬成 `ShopFrame`（商店底板和细栏）、`BattleColumn`（战斗区那一列）；天赋和事件的流程约 115 行在 A1 之后搬出去 | 做 |
| A3 | `TalentLayer`、`EventLayer` 抽基类 | 约 60 行相同（标题、收起、齿轮、压暗、布局的前半），`EventLayer` 已经在借 `TalentLayer` 的常量。抽 `FoldLayer` | 做 |
| A4 | 点选目标收成一条路 | `BuildBoard.picking` 一个变量三种类型（卡牌节点、`true`、空），效果牌和事件各走一条路；`DragLayer` 一个类管拖动和点选两种模式，靠"这个 id 是不是事件"猜图标。统一成一个入口，点选拆成单独的一层 | 做 |
| A5 | 卡牌"从哪来"从标记改成字段 | `BuildBoard` 用 `set_meta` 记 `shop`、`pending`、`offer`、`near`、`bought` 等，约 40 处读写，测试和截图也伸手读。改成 `card.gd` 上有类型的字段 | 做 |
| A6 | 战斗的阵容只走一条路 | `global_var` 的四个并列数组和 `options.lineups` 传的是同一场战斗，冒险里那四个数组写了没人读。统一成 `options`，`global_var` 只留"是不是手机" | 做，放最后（牵涉科研、闯关、测速的命令和测试） |
| A7 | `run_state.gd`（1805 行）拆 | 方法被页面直接调、也被对局记录按名字调，硬拆只会多一层转发。只把存和读（约 155 行）拆成 `run_state_codec.gd`，`RunState` 留三个转发 | 做这一块，主体不拆 |
| A8 | `talent_engine.gd`（1013 行）拆 | 全队的加成（约 210 行）、对着一张牌做的（约 160 行）各拆成一个文件。Godot 里跨类引用静态函数的登记表行不行没验证过 | 先搬一个函数试，行就拆，不行就不拆 |
| A9 | 事件借天赋的执行函数 | 现在造一个假的天赋项（带一个标记）骗过去。给执行函数传一个明确的上下文 | 做 |
| A10 | `card_face.gd` 的静态部分 | 纹理和背景的静态函数约 90 行挪成 `CardArt`；主体（一条画的线）不拆 | 做 |
| A11 | `battle_manager.gd`（1069 行）、`card_detail.gd`（760 行） | 前者是一条按事件日志回放的线，拆开要传一堆状态；后者收益一般 | 不拆 |
| A12 | 旧的命名 | `load_card`、`global_var`（小写的类名）、战斗的根节点叫 `main`、`_on_to_test_mode` 指科研模式等，改名牵涉场景文件和测试 | 不做 |

### 4.2 会改变行为或格式的

| # | 事项 | 说明 | 建议 |
|---|---|---|---|
| B1 | "点一下"的位移阈值 | "按下、松开没怎么动才算点"有五份，阈值是 12、14、16 三种。收成一个时统一成 12 | 统一（差别只有几个像素） |
| B2 | 盖着的层"停住下面的页面" | `Modal` 留了一个 `pause_below` 的口子，九处调用没有一处打开，注释自己写着"现在都传不停" | 删 |
| B3 | 存档里的"第几次打这个对手"（`attempt`） | 界面上没有任何地方用（对局记录里另有每回合重来几次）。删要升存档的版本 | 不动 |
| B4 | 待选的牌的来源字段 | 四种来源各用不同的键（`item`、`talent`、`event`），置换的 `item` 还可能是事件的 id，多处要判"是效果牌还是事件"。统一要升存档和记录的版本 | 这一轮不做，下次升版本时带上 |
| B5 | 每个玩家存一份经济规则 | 没有任何地方改它，却进了每个存档和每回合的记录。去掉的话旧存档读回来会用新的数值 | 只改注释 |

### 4.3 留还是删

| # | 事项 | 说明 | 建议 |
|---|---|---|---|
| C1 | `just experiment` 和唯一的实验脚本 | 一次性的历史（结果在存档的报告里），也是这条命令唯一的示例 | 整套删（命令、脚本、三处文档里的说明） |
| C2 | `.github/workflows/test.yml` | CI 在 GitHub 上是手动停用的，文件还在 | 留着（恢复时用得上） |
| C3 | `lobby.py`（1367 行） | 整局模拟已经定版 | 不拆 |

### 4.4 计划归档

33 份计划里 28 份做完了，可以挪到 `docs/plans/archive/`。但有两件事让它比看上去大：

- 活文档和代码注释里指着这些计划的路径约 290 处，挪了都要跟着改；被挪的计划里指向 `../design/` 的相对链接约 40 处要多加一层。这部分可以用脚本改，再逐处核对。
- 有几份活文档直接把计划的章节当规则的出处（`data/README.md`、`save-data.md` 指着冒险逻辑计划的第 3 节、标签计划、效果牌计划）。直接挪走，等于活文档指着存档读规则。

建议的做法：

1. 冒险的规则抽成一份活文档 `docs/design/adventure.md`：来源是 `adventure-mode.md`（它被当作现行规则引用，但状态还写着"做到第 2 步的一半"，多处是将来时）和各计划里被当规则引用的章节。只写现行的规则。
2. 四份讲现行交互规则的（`adventure-mode.md` 抽完之后、`shop-build-ui.md`、`interaction-unify.md`、`adventure-mvp-ui.md`）：规则已经在 `art-direction.md` 里的，引用改指过去；这一轮先不逐条对实现，留在 `docs/plans/`，开头标明"交互规则以界面规范为准"。
3. 其余 28 份挪进 `archive/`，路径用脚本改。代码注释里指着计划章节的，能指到活文档的改指活文档，纯属出处说明的改成新路径。
4. `docs/README.md` 的索引分成"现行的规则""进行中的计划""存档"三张表。

如果觉得这一条动得太多，退一步的做法是不挪文件，只做第 1 步和第 4 步。

## 5 不做的

- 不加功能，不改数值，不改战斗规则；`BattleSim` 和 Rust 版的结构不动。
- 存档里的"第几次"、待选的牌的来源字段、按玩家存的经济规则（见 4.2）。
- 界面规范第 1–4 节里的像素尺寸、三份交互规则的正文，这一轮不逐条对实现。
- 存档的报告、接手调查、做完的计划的正文不改（只挪位置、改相对链接）。

## 6 怎么做

一个 issue，四个 PR，一个合了再开下一个（后面的要在前面的基础上搬）：

| PR | 内容 | 验证的重点 |
|---|---|---|
| 1 核心逻辑和命令行 | 3.1，A7、A8、A9 | `run-demo`、`adventure-stats` 的输出逐字相同；旧的对局记录和存档照样读、照样重演 |
| 2 界面 | 3.2，A1–A6、A10，B1、B2 | PC、手机全量截图和清理之前逐张对比（像素相同，或说明哪里不同、为什么）；页面的冒烟检查 |
| 3 测试和工具 | 3.3，C1 | 测试的组数、每组的条数和清理之前一样；截图的张数一样 |
| 4 文档和归档 | 3.4，4.4 | 文档里的相对链接都指得到；代码注释里的计划路径都存在 |

每个 PR 里一类一个提交（死代码、一种重复、一处结构），方便回看和回退。每个提交之后 `just test` 通过。

每个 PR 开工前先存一份基准：`run-demo` 几个种子的输出、`adventure-stats` 的输出、全量截图。

开发中发现清单以外的同类问题：小的顺手做并在汇报里列出；会改行为或格式的停下来问。

## 7 验收

- `just test`、`just tools-check`、`just rs-check` 通过；退出时的泄漏不超过现在（2 个对象）。
- `just diff-sim` 零差异（PR 1 之后跑一次，确认没碰到结算）。
- 第 6 节各 PR 的验证重点。
- `RunState.VERSION`、`RunRecord.FORMAT`、`RunSave.VERSION`、`BattleSim.VERSION` 都不变。
- 清理之前存的一份对局记录、一份存档，清理之后读得出、重演对得上。
- 行数：`run_tests.gd`、`capture.gd` 各到两百行以内；`build.gd` 到七百行上下；`run_state.gd` 到一千五百行上下。
