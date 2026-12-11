# AGENTS.md

牛马自走棋（autochess-v1）：Godot 4.7.2 卡牌自走棋，单机为主，计划加局域网对战，移动端优先、兼顾 PC。
与用户用中文交流，卡牌用中文名沟通。

## 现状

- **做到哪了**：卡牌（87 张角色、57 件装备，1★–5★，数据已定版）、战斗结算（GDScript 和 Rust 两版）、界面和战斗演出、设置和存档、阵容码、卡牌觉醒、卡图（144 张，基础版）都已完成。正在做冒险模式：对局状态的纯逻辑和带商店的备战页面做完了，接着是最小可玩版本的后一半（对手库、选对手、卡包、生命、存档点和"重来"）：样稿和素材已出（定下来的做法在 `docs/plans/adventure-mvp-ui.md`，规则 `docs/plans/adventure-mode.md`）；逻辑部分（`docs/plans/adventure-logic.md`，issue #63）的流程（一局的流程 `AdventureRun`、存档 `RunSave`）和第一批天赋（`TalentDB`，138 条）做完了；界面（`docs/plans/adventure-ui-dev.md`，issue #64）也做完了（3a 完整的一局，3b 天赋卡、图标、牌子和概况里的天赋、利息金币的两种变化）。路线图阶段一的第一件，选天赋改成可以收起的弹窗、待选的天赋和牌分开管（`docs/plans/talent-popup.md`，issue #69，PR #70）做完了。最后一件，对局记录和主菜单的单人模式（`docs/plans/run-record.md`，issue #71）：记录本身（PR 1，#72：游戏版本、数据指纹、记录器、读档的宽松规则、`just run-record`）和主菜单、对局记录的页面（PR 2：主菜单五项、单人模式的选择框、对局记录的列表和一局的页面、看战斗）都做完了（0.2.0，tag `v0.2.0`）。阶段二的第一件，加成的标签（`docs/plans/card-tags.md`，issue #74，PR #75）做完了：牌带着加成的标签（一项 `{card, tags, equip}`）、`CardTags` 的登记表和合并、卡面上变了的数标紫和细看面板的"加成"（列出所有原因，"附加"）、全队的加成（天赋按场上的阵容现算）、第二批里战斗力加成和种族条件的 16 条天赋（t139–t154）。第二件，对着目标用的效果牌和成长装备（`docs/plans/target-items.md`，issue #76，PR #77）做完了：效果牌能对着一张牌用（13 种：复制、进化、重铸、置换、打标签、呼朋引伴；拖到场上的目标或点选目标）、效果牌能卖出（0 金币）、成长装备（衍生卡，特殊技能是每回合开始时携带的角色战斗力永久 +6）、全场进化、手里的牌每回合变，第二批里用到它们的 24 条天赋（t155–t178）。选定天赋之后存一次档（PR #79）做完了。第三件，特殊事件（`docs/plans/events.md`，issue #78，PR #80）做完了：七个事件（补给、复制、特训、变化、熔炼、魔鬼交易、精英，`data/events.json`）、和选天赋一样可以收起的弹窗、选定和办完各存一次档、精英（下一回合只打一个，往后取对手）、战斗结束时的触发和草稿 201（t179）；同一个 PR 里还加了额外的天赋（不占座的：别的天赋给的、事件给的、调试版拿的）的显示：牌子上三个座后面的"+N"、概况里"额外"一行和来源；审后改了一轮（点选目标的已选框、叉和取消规则，天赋的来源改成 `source`，t179 改到第 1 次天赋）。调试工具（`docs/plans/debug-tools.md`，issue #81，PR #82）做完了：设置里的开发模式（`GameSettings.dev_mode`，默认关），冒险的调试控制台（金币、生命、赢输这一回合、机器人代打、拿一张牌和效果牌、指定下一次天赋、给一条天赋、指定下一个事件）、对局记录里从某一回合接着打（"从这里开始""接着打"）、构造对局的命令 `just run-build`（`tests/builds/` 有七份脚本）；`RunState.VERSION` 7、`RunRecord.FORMAT` 5。用户试玩调试工具之后的界面小优化（issue #83，PR #84）做完了：收起商店下面的"调试"、选的面板的搜索框、待选的牌拖到场上、小头像点开细看和觉醒的流金、对局记录里看天赋和事件。接下来的安排（0.x 版本的五个阶段）在 `docs/roadmap.md`。每个阶段做了什么、对应的计划和 issue 见 `PROCESS.md`，路线图见 `docs/roadmap.md`，计划的索引见 `docs/README.md`。仓库 `main`，远程 `jayncp/autochess-v1`（公开）。
- **可用**：科研模式（自由摆阵对战，可以用觉醒牌，阵容码导出、导入）、闯关（2 个解谜关，记录通关；数值校正后待重做，见 `docs/design/levels.md`）、图鉴（可以切到觉醒版）、战斗演出（速度、跳过）、设置。冒险：从第 1 回合打到通关或出局的一局：带商店的备战页面、左下角的牌子（回合、生命、天赋；额外的天赋是三个座后面的"+N"）和概况、两个对手选一个、赢了拿卡包（手牌里的效果牌，打开三选一：点一张进手牌，或拖到场上、手牌里的某处）、输了平了两种重来（调整阵容回到开战前、重来这回合回到选定对手时）或继续、第 3、7、11 回合选天赋（可以收起的弹窗，天赋没选时商店照常、只是不能选对手开战；天赋卡，删掉的烧散、下面那张翻开，选中的飞到牌子上的座；179 条，含全队的加成、种族条件、给对着目标用的效果牌的和战斗结束时的）、第 5、9、13、15 回合两个特殊事件选一个（和选天赋一样可以收起的弹窗、事件卡；补给、复制、特训、变化、熔炼、魔鬼交易、精英；对着牌做的点选目标，变化、熔炼摆出三张选一张；精英的回合只有一个对手；调试控制台里能指定下一个事件、指定下一次天赋、给一条天赋）、加成的标签（卡面上被加成改过的数是紫色，细看面板有"加成"一栏）、利息翻倍和上限 6 的利息金币、对着一张牌用的效果牌（拖到场上的目标上，或点"使用"进入点选目标；调试控制台里能拿任意一张）、不想要的效果牌卖出（0 金币）、成长装备、快速升级和清仓、三种结算页、保存并退出和单人模式选择框里的"继续 / 新的一局"；开发模式（设置里，默认关）开着时收起商店下面有"调试"（调试控制台；拿一张牌、天赋的面板能搜）；每一局自动存对局记录（列表：留着、删除，来自旧版本的（别的记录格式）只一行、能删；一局的页面：每个回合的对手、阵容、结果、重来几次，看战斗、分享，头像点开细看（带着当时的加成），天赋、事件悬停或点一下弹出说明，开发模式开着时"从这里开始""接着打"；用过调试的、接出来的、构造出来的在列表里有标记；`just run-record` 打印和重演，`just run-build` 按脚本构造一局）。主菜单五项：单人模式（选择框里是冒险、闯关、对局记录）、多人模式（未开放）、科研模式、图鉴、设置。设置页面最下面显示游戏的版本。线下对战未实现。
- **战斗结算**：纯逻辑模块 `scripts/core/battle_sim.gd`（`BattleSim`），输出结果和事件日志；装备合并和各种显示顺序在 `CardDB`，加成的标签怎么作用到卡上在 `CardTags`（单位可以带角色、装备各自的标签，不带时和原来一样；Rust 版不认标签）。战斗场景 `scenes/battle/battle_manager.gd` 只按事件日志回放动画。Rust 版在 `engine/`，只算结果、供批量模拟（命令行和 Python 绑定，`tools/` 默认用它），GDScript 版是规则的基准实现。
- **对局状态**：`RunState` 管一局里备战那一半（金币、经验、等级、商店、手牌、队列、买卖升级、摆阵、三张合成、效果牌（卡包、快速升级、清仓、对着一张牌用的，`ItemDB`；`use` 多带一个目标的位置，`targets` 列出能用的；能卖出，得 0 金币）、待选的天赋（排队）和待选的牌（后来的先选；`choose_card` 可以带放到哪 `to`，同从商店拖）、待处理的事件（选、办一步、放弃或停下；处理过的记在 `event_log`）、生命、打完一场之后的事、天赋的状态（天赋池、摆 6 张、删和选）、调试的操作（`debug_*`：金币、生命、拿一张牌、效果牌，指定下一个事件、下一次天赋 `next_talent`，给一条天赋）），它的存和读在 `RunStateCodec`，牌库 `CardPool` 和统一的抽取，对局设定 `RunConfig`；页面只调它的操作、问它的数。手牌、队列里一张牌是一项 `{card, tags, equip}`（装备自己也是一项 `{card, tags}`），搬动时整项搬；一个位置上的牌现在的标签问 `tags_at`（场上的接上全队的加成）。拿到的天赋记着来源 `source`（`{kind, id}`：`talent` 别的天赋给的、`event` 事件给的、`debug` 调试控制台给的；自己选的是空的、占座，有来源的是额外的天赋，`AdventureRun.extra_talents`）。天赋的定义在 `TalentDB`，天赋自己的那一层（"什么时候"的登记表、触发和计数、拿到时、一直生效的）在 `TalentEngine`；"做什么"（一次性的和对着一张牌做的，写法的校验和执行，带明确的上下文 `RunEffects.Context`）在 `RunEffects`，天赋、特殊事件、效果牌共用；全队的加成（"给谁"、条件各是一张登记表，按场上的阵容现算）在 `TeamBonus`。特殊事件的定义在 `EventDB`（随回合变的数写成 `by_turn`）。加成的标签（种类的登记表、合并、细看面板的文字）在 `CardTags`。冒险模式的一局 `AdventureRun`（调试的赢、输这一回合 `debug_win`、`debug_lose`（不开战，走平常的结算）和代打的标记 `debug_bot`；从对局记录的一个回合接着打 `start_from`；每回合抽两个对手、天赋的回合摆出天赋、事件的回合摆出两个事件（自己的随机数）、精英的回合只有一个对手、对手按天赋补偿、选定、开战、结算、出局和通关、存档点（进入回合、选定天赋、选定事件、事件办完或放弃、选定对手；`SAVE_OPS` 和 `is_save_point` 是"在这一刻存一次"的入口，事件办到一半不存）和"重来"）和它的存档 `RunSave`（`run.json`）、对局记录 `RunRecord`（`records/adventure/`：边打边记每回合开始时的状态和做成了的每一步操作，打完写成 `.json.gz`；重演和核对；照记录的一笔再做一次 `apply_op`（重演、"接着打"、构造对局共用）；能不能从某一回合接 `can_continue`（同读档的规则），文件头的 `from`、`built`、`debug`；只读当前格式 `RunRecord.FORMAT` 的记录）、构造对局 `RunBuild`（按脚本跑一局，`just run-build`）只属于单人：`RunState`、`AdventureRun` 的操作做成之后调一个可选的回调 `on_op`，记录接在上面。读档用宽松的规则（只有认不得的卡、天赋、效果牌才作废）。游戏的版本号（项目设置里）和数据的指纹在 `GameVersion`。JSON 的读写共用的小工具（整数变回整数、先写 `.tmp` 再改名、读带版本号的文件、随机数的存和读）在 `JsonIO`。经济规则的数在经济表 `docs/design/economic-system.xlsx`，导出到 `data/economy.json`（说明 `docs/design/economy.md`）。
- **觉醒**：三张相同的角色合成一张觉醒牌，规则 `docs/design/awakening.md`；觉醒牌在 `data/awakened.json`（`just awaken` 生成），两种结算、科研模式、图鉴、阵容码、细看面板、快看都认得。
- **平衡**：数值按对局阶段搜索均衡阵容来校正，整局模拟只用来找明显的毛病；留下的（5★ 装备集中、一批没人用的牌、存钱走不通）给真人试玩和天赋系统。方法和经验见 `docs/design/card-design.md`、`docs/design/balance-notes.md`，工具见 `tools/README.md`。
- **卡牌设计表**：`docs/design/card-workbook.xlsx`（角色、装备、出场率三页由 `just workbook` 生成，觉醒页由 `just awaken` 生成，说明、词条手写）。天赋的实装表 `docs/design/talent-workbook.xlsx`（`just talents` 从 `data/talents.json` 生成；说明里的数是占位符，表里和游戏里都由 `TalentDB.desc` 按数据填）；天赋的草稿和审核意见在用户桌面的天赋设计表里（仓库外，只读）。
- **界面和美术**：规范 `docs/design/art-direction.md`。样稿、卡图的原图和脚本在仓库外的 `../design-workspace/`（先读它的 `README.md`）。
- 已知 bug 都已修复；规则的待实现项见 `docs/design/battle-rules.md`。

## 核心规则（详见 `docs/design/`，以 `docs/decisions.md` 为准）

- 卡牌数值以 `data/cards.json` 为准，中文名以 `i18n/data.csv` 为准；旧表格只作参考。
- 核心理念"大毒盾"：大克盾、盾克毒、毒克大。致命+庇护叠加是天花板级机制。
- 战斗是确定性的：只有交战位互相攻击。
- 一个时间节点从上到下：特殊技能（记 → 增 → 删 → 改 → 加 → 减 → 醒 → 财）→ 被唤醒的一组 → 原本的一组；每组按 狂暴 → 集结 → 支援 → 振奋 → 腐蚀 → 湮灭 分拍（作用对象由近及远，先加后减），双方同一拍同时生效。时点中途不判死。
- 伤害流程：庇护（带层数，每次消耗一层）→ 坚固 → 扣战斗力。
- 平局：连续 20 次交战无人阵亡。
- 格子模型：装备像一张卡盖在角色卡上，时机、基础技能各两格，特殊技能一格；逐格覆盖（数据里用 `"clear"` 表示清空），再把两格合并。通常角色填 1、装备填 2，就是叠加。战斗力不分格，直接相加。
- 术语见 `docs/design/battle-rules.md` 第 1 节，卡面写法、显示顺序、分隔符见第 7 节：用"基础技能"不用"普通技能"，卡面不说"在场"。
- 规则的现行规范和待实现项见 `docs/design/battle-rules.md`。
- 平衡：角色和装备各自平衡；数值按对局阶段搜索均衡阵容来校正（验收：没有废卡、没有一家独大，`docs/plans/balance-tuning.md`）。不给各星级定强度目标，警戒线见 `docs/design/card-design.md` 第 1 节。
- 羁绊暂不做；升星只有"三张相同的角色合成觉醒牌"这一种（`docs/design/awakening.md`）。

## 目录

- `data/`：`cards.json`（一卡一行）、衍生卡 `derived.json`（成长装备，不进牌库、图鉴不列）、特殊事件 `events.json`、觉醒牌 `awakened.json`（`just awaken` 按各卡的方案 `awaken-templates.json` 生成，不要手改）、经济规则 `economy.json`（`just economy export` 从经济表导出，不要手改）、`levels.json`、冒险模式的回合表 `adventure.json`、对手库 `opponents.json`（`just balance lobby opponents` 生成，不要手改）、效果牌 `items.json`、天赋 `talents.json`（改了要跑 `just talents`），字段见 `data/README.md`
- `i18n/`：翻译表 `data.csv`（`card.<id>`、`race.<id>`、`timing.<id>`、`timing_desc.<id>`（时机说明）、`keyword.<id>`、`keyword_desc.<id>`（词条说明）、`effect.<id>`（描述型特殊技能的整句）、`level.<id>`、事件 `event.<id>`、`event_desc.<id>`、`event_option.<事件>.<选项>`，事件卡上列的短名字 `event_option_short.<事件>.<选项>`（可以没有））、`ui.csv`（`ui.<场景>.<名称>`）
- `scenes/`：场景和脚本放在一起
  - `app/`：启动场景
  - `menu/`（主菜单，单人模式的选择框 `SoloSelect`：冒险的三种情况、闯关、对局记录）、`records/`（对局记录的列表 `RecordList`、一局的页面 `RecordPage`）、`sandbox/`（科研模式）、`level/`（关卡选择和布阵）、`adventure/`（冒险模式：备战页面 `build`（`AdventureBuild`）、卡牌和拖放 `BuildBoard`、商店的底板和收起后的细栏 `ShopFrame`、经济区 `EconPanel`、商店牌和待选的牌的标注 `ShopOffer`、收起后的简写 `ShopMini`、合成的动画 `MergeFx`、概率表 `OddsTable`、按住 Tab 的快捷键 `KeyHints`；左下角的牌子 `RunPlaque`、回合和生命的样子 `RunLook`（牌子、概况、结算页、选择框、对局记录共用）、战斗区那一列 `BattleColumn`、对手那一行 `FoeRow`（整行能点）、强弱的牌子 `TierBadge`、选对手的一层 `PickLayer`、占商店位置的待选 `PendingPanel`（只放待选的牌）、可以收起的弹窗 `FoldLayer`：选天赋的 `TalentLayer`、特殊事件的 `EventLayer`（两个弹窗的流程 `TalentEventFlow`），事件卡 `EventCard`、调试控制台 `DebugConsole`、它的选的面板 `ItemChooser`（带筛选和搜索框）、打开卡包的动画 `PackFx`、回合进度 `RoundTrack`、这一局的概况 `RunStatus`、结算页 `RunSummary`）、`battle/`（战斗界面，结束时的按钮由开战的一方给（`options`）；`battle/fx/` 是战斗特效：飘字 `FloatBadge` 和飘字层 `BadgeLayer`，特效 `FxEffect` 和特效层 `FxLayer`，烧散的着色器和 `Dissolve`（阵亡的卡、删掉的天赋卡））、`book/`（图鉴）、`settings/`（设置）
  - `components/`：卡牌、卡位（`CardSlot`）等共用组件；`components/card/`：卡牌根节点 `card.tscn` 管拖放和悬停，卡面由 `CardFace`（`card_face.gd`，含未知的牌、觉醒牌的流金蒙版）画，`load_card.gd` 按 id 生成卡牌、给出卡面文字和觉醒后变了什么，`UnitPortrait` 是圆形头像（关卡详情的；只有圆的 `small`，能点开细看的 `unit`；觉醒的盖着流金），快看 `CardPeek`，细看面板 `CardDetail`；取卡图的唯一入口和卡图背景、没有卡图时的占位 `CardArt`；`components/talent/`：天赋卡 `TalentCard`、天赋的图标 `TalentBadge`（还没拿到的画成座）、天赋的小牌子 `TalentTip`；`components/board/` 是布阵界面共用的布局、拖放（`BoardDrag`）、压暗和画区域的一层 `ZoneLayer`：拖动层 `DragLayer`（跟手的小卡、大图、能放的区域和动作名）、点选目标的一层 `TargetLayer`（冒险模式；`BuildBoard.start_pick` 是唯一的入口），阵营旗帜；`components/ui/` 是界面控件（共用的颜色和字体 `UiStyle`、画法的小工具 `UiDraw`（一行字居中、菱形、虚线框、抖一下）、`UiButton`、只有图标的 `HitButton`、`MenuItem`、盖在页面上的一层 `Modal`、`Dialog`、齿轮菜单 `GameMenu`、`FilterOption`、`TabButton`、"我方 / 对方"的切换 `SideToggle`、阵容码面板 `LineupCodePanel`、手机的安全区 `SafeArea`、金币 `Coin`、代码里搭界面的一行字、金色的标题、蓝底的小牌子 `UiLabel`、搜索框 `SearchBox`、可以点的底板 `TilePanel`（选择框的块、对局记录的一行）、金色标题着色器）
- `scripts/`：`core/`（`CardDB`、`LevelDB`、`BattleSim`、加成的标签 `CardTags`；阵容码的读写 `LineupCode`；设置 `GameSettings`、进度存档 `SaveData`；对局状态 `RunState` 和它的存和读 `RunStateCodec`、对局设定 `RunConfig`、牌库和抽取 `CardPool`、效果牌 `ItemDB`、天赋 `TalentDB` 和天赋的引擎 `TalentEngine`、天赋、事件、效果牌共用的效果 `RunEffects`、全队的加成 `TeamBonus`、特殊事件 `EventDB`、自动运营的机器人 `RunBot`（打一个回合 `play_round`、代打 `take_over`）、冒险模式的一局 `AdventureRun` 和它的存档 `RunSave`、对局记录 `RunRecord`、构造对局 `RunBuild`；游戏的版本和数据的指纹 `GameVersion`；JSON 的读写的小工具 `JsonIO`）、`global_var.gd`（场景之间共享的静态变量：是不是手机；开战的阵容由开战的一方交给战斗页面的 `options`）
- `cli/`：GDScript 无头命令，如 `sim.gd`（批量模拟）、`build_theme.gd`（生成主题）、`run_demo.gd`（冒险模式一局的演示）、`adventure_stats.gd`（冒险模式的统计）、`opponents.gd`（列出对手库）、`talent_descs.gd`（填好数的天赋说明，`just talents` 用）、`talent_fit.gd`（天赋的说明按卡面的字数过一遍，`just talent-fit`）、`run_record.gd`（对局记录的概要和重演，`just run-record`）、`run_build.gd`（构造对局，`just run-build`）；`common.gd` 是几个命令共用的小工具（胜平负和结束方式的中文、读文件的参数、名字）
- `assets/`：`cards/<id>.png`（卡图，透明底 512×512，由仓库外的 `../design-workspace/cards/` 生成，不要手改；以后新加的卡没有卡图时，卡面上显示淡显的种族图标）、`items/<id>.png`（卡包的卡图，同样是仓库外的 `../design-workspace/packs/` 生成，不要手改）、`backgrounds/`、`ui/`（主题 `theme.tres`、图标、卡牌边框和法阵、控件贴图、飘字的饰板 `ui/fx/`、冒险模式的图标 `ui/adventure/`、别的效果牌的卡图 `ui/items/`、事件的图标 `ui/events/`、天赋的图标和天赋卡 `ui/talents/`，都由脚本生成）、`fonts/`（子集化的字体和字体变体）
- `tests/`：测试（入口 `run_tests.gd` 只管调度；逻辑测试共用的 `run_harness.gd`、页面测试（和截图）共用的 `page_harness.gd`、战斗用例的工具 `battle_harness.gd`、临时文件的目录 `test_files.gd`；数据检查 `data_tests.gd`、阵容码 `lineup_code_tests.gd`、对局状态 `run_state_tests.gd`、冒险模式的流程 `adventure_tests.gd`、对局记录 `run_record_tests.gd`、天赋 `talent_tests.gd`、加成的标签 `card_tags_tests.gd`、对着目标用的效果牌 `target_items_tests.gd`、特殊事件 `event_tests.gd`、调试工具 `debug_tools_tests.gd`、战斗用例和规则的单元测试 `battle_tests.gd`、卡面文字 `card_text_tests.gd`、存档 `save_tests.gd`、回放检查 `replay_tests.gd`；冒烟流程 `smoke_tests.gd` 串起各页面测试：科研模式 `sandbox_page_tests.gd`、闯关 `level_page_tests.gd`、图鉴 `book_page_tests.gd`、冒险模式备战页面的商店那一半 `shop_page_tests.gd`、一局的流程（选对手、卡包、重来、天赋、事件、存档、结算页）`adventure_page_tests.gd`、主菜单和对局记录的页面 `records_page_tests.gd`、调试工具的页面 `debug_page_tests.gd`、手机的安全区 `safe_area_tests.gd`）；截图在 `tests/tools/`（入口 `capture.gd`，按组分在 `capture_*.gd`）；构造对局的脚本在 `tests/builds/`。规则用例和测试卡在 `tests/cases/`（规则用例只用测试卡，Rust 版共用；阵容码的用例用正式卡），说明见 `tests/README.md`
- `engine/`：Rust 版结算（Cargo 工作区，带 `.gdignore`），和 GDScript 版逐函数对应、逐场一致，说明见 `engine/README.md`
- `tools/`：Python 分析和平衡实验、美术素材生成（uv 管理，带 `.gdignore`；批量模拟通过 Rust 版的 Python 绑定，第一次运行时自动编译），说明见 `tools/README.md`；数值试验（分阶段的阵容搜索）在 `tools/autochess_tools/balance/`，数据在 `tools/balance/`；经济系统的估算在 `tools/autochess_tools/economy/`；卡牌觉醒的生成在 `tools/autochess_tools/awaken.py`（觉醒牌只在这里生成）

## 命令

- 运行：`just run`，在电脑上按手机的样子运行：`just run-phone [窗口大小]`（手机比例的窗口、按手机操作、模拟安全区）；冒险模式的演示：`just run-demo [种子] [回合数] [strong]`（机器人从第 1 回合打到通关或出局，打印每一步：对手、天赋、事件、开卡包、买卖摆阵、战斗、结算；中途存读一次并核对）；冒险模式的统计：`just adventure-stats [局数]`（机器人按四种打法各打几百局，每个回合的胜率、生命，出局的回合、通关的比例；只看曲线的形状）；对手库：`just opponents [档 …]`（按档、体系列出来，卡名是中文）；对局记录：`just run-record <文件>`（打印一局的概要；版本和数据指纹都和现在的游戏一样时重演一遍，每回合核对，对不上报是第几回合）；构造对局：`just run-build <脚本.json>`（按脚本代打、赢输、做游戏里的操作，写成一份对局记录放进玩家的对局记录目录、标上"留着"；`tests/builds/` 有几份）；测试：`just test`（Godot 的测试约 25 秒，最后跑 Rust 版的测试；说明和维护方法见 `tests/README.md`）
- Rust 版：`just rs-test`（测试，含共用用例）、`just rs-check`（`cargo fmt --check` 和 `cargo clippy`，含 Python 绑定，警告当错误）
- 批量模拟：`just sim <输入.jsonl> <输出.jsonl> [--cards <额外卡牌.json>] [--trace] [--threads N]`（Rust 版，单线程约 57 万场/秒，默认用全部核心）；`just sim-godot`（Godot 版 `cli/sim.gd`，格式相同，单进程约 4300 场/秒，`--log` 带事件日志）
- 对拍和测速：`just diff-sim [场数] [--cards 额外卡牌.json]`（同一批随机对局分别用 Godot 和 Rust 跑，逐场比较，默认 100 万场）、`just bench`；`just rs-build` 构建 Rust 版的命令行并更新 Python 绑定（上面几条会自动先做）
- 关卡检查：`just level-check [关卡文件.json]`；回放时长：`just replay-time [场数] [--stars 1,2] [--awakened]`（1 倍速，随机对局的平均、P90、各段落和最长的时点；`--awakened` 角色都换成觉醒版，阵容一一对应）；数值试验：`just balance <模块> [参数]`（`run` 六个阶段的阵容搜索、`check` 复核一张卡、`compare` 比较报告、`sheet` 读写试验表，流程见 `tools/README.md`）；经济系统：`just economy <模块> [参数]`（`export` 把游戏要用的数写成 `data/economy.json`，改了经济表要重跑，测试会核对；`price` 给均衡阵容算期望花费和凑齐的回合，`report` 做成一页图表，读 `docs/design/economic-system.xlsx`）；卡牌觉醒：`just awaken`（按方案写觉醒牌 `data/awakened.json` 和设计表的"觉醒"页），按金币约束的搜索是 `just balance gold run/report <回合>`，整局模拟是 `just balance lobby run/report/check`（演化、出报告、定点检查一处数据改动，用法见 `tools/README.md`）；卡牌设计表：`just workbook`（改了卡牌数据、卡名、卡图之后重跑，测试会核对）；天赋的实装表：`just talents`（改了天赋的数据或文字之后重跑，测试会核对）；天赋的说明按卡面过一遍：`just talent-fit`（按选天赋时 PC、手机上天赋卡的大小，列出放不下的和正好占满的）；Python 检查：`just tools-check`
- 美术素材：`just fonts`（字体子集）、`just art`（图标、卡框、法阵、控件贴图、飘字饰板，之后重建主题）、`just theme`（只重建主题）；截图：`just shots <目录> [宽度] [高度] [nosafe]`（需要窗口；环境变量 `SHOTS` 给了组名时只截那一组，见 `tests/README.md`；画在固定大小的视口里，手机宽度 2376 也是原尺寸，按样稿模拟手机的安全区，给 `nosafe` 不模拟）。规范见 `docs/design/art-direction.md`
- Godot：`/Applications/Godot.app/Contents/MacOS/Godot`（`justfile` 里可用环境变量 `GODOT` 覆盖）
- 无头脚本：`... --headless --path . --script <file.gd>`
  - 脚本 `extends SceneTree`；
  - 跑战斗直接用 `BattleSim.simulate(p1, p2)`，不需要场景（测试工具见 `tests/battle_harness.gd`）。

## 文档（索引见 `docs/README.md`）

- `docs/decisions.md`：决策记录，已拍板的事项以它为准
- `docs/roadmap.md`：路线图和功能待办
- `docs/design/`：设计总纲、战斗规则、卡牌数值、调数值的经验 `balance-notes.md`（活文档）；`balance-report-*` 是带时效的快照；卡牌觉醒的规则 `awakening.md`；经济系统的规则和估算 `economy.md`，数字在 `economic-system.xlsx`
- `docs/takeover/`：接手调查快照，不再更新
- `docs/plans/`：各阶段计划

## 外部资料（只读，不要修改）

- `../自走棋20240211/`：桌游期策划（卡牌表、规则表、战斗流程）
- `../自走棋辅助/`：旧 Python 结算和关卡枚举脚本
- `../自走棋godot资源库/`：美术原图、PSD、旧版代码

## 约定

- 文档放 `docs/`，计划放 `docs/plans/`，复杂任务记在 `PROCESS.md`。
- 先做中文版，预留 i18n：
  - 内部一律用英文 id，显示文字一律走翻译表：场景里写 key，代码里用 `tr()`；
  - 给开发者看的报错信息可以直接写中文；
  - 改了 CSV 后要重新导入（`godot --import`），生成的 `*.translation` 一起提交。
- 新增卡牌：在 `data/cards.json` 按序号加数据，`i18n/data.csv` 加中文名（阵容码按卡名认卡：卡名不能和别的卡重复，不能含 `+`、`/`、`*` 和全角的 `＋`、`／`、`＊`；觉醒牌的卡名是原卡名加 `*`），`assets/cards/<id>.png` 放卡图（没有就先不放）；新词条还要加 `keyword.<id>` 和 `keyword_desc.<id>`；描述型特殊技能一种效果一个 id 加参数（先在 `docs/design/battle-rules.md` 6.3 找同类），新效果加 `effect.<id>`。测试的数据检查会核对翻译是否齐全，并列出还没有卡图的卡。
- 调试的入口（冒险的调试控制台、对局记录的"从这里开始""接着打"）只看 `GameSettings.dev_mode`（设置里的开发模式，默认关，所有的包里都有这个开关）；测试、截图里要用的地方自己打开。调试的每一项都是一步正常的操作，记进对局记录（文件头记 `debug`），重演照样对得上。
- 存档在 `user://`（目录 `niuma_autochess`），文件和字段见 `docs/design/save-data.md`（含对局记录 `records/adventure/`）；改存档格式时按那里的规则升版本，改了对局记录的结构 `RunRecord.FORMAT` 加一。测试和截图的临时文件放在带进程号的目录里（`user://test_<进程号>/`、`capture_<进程号>/`，`tests/test_files.gd`），两个进程同时跑不会互相覆盖，不读写玩家的存档。
- 游戏的版本 `x.y.z` 在项目设置里（`application/config/version`），手动改：每个阶段性成果加中间一位，中间的试玩包加最后一位；阶段性的版本打 tag（`v0.2.0`）。
- 协议暂定：代码 AGPL-3.0-or-later，美术/数据/文档 CC BY-SA 4.0。
- 开发流程：阶段性任务先在 `docs/plans/` 写计划，用户确认后开 issue，在分支上开发，通过 PR 合并；小修改直接提交到 main。
- 每次开 PR 之前检查文档：`AGENTS.md`、`PROCESS.md` 和 `docs/` 下的活文档，删掉过时内容，同步代码改动，更新进度。
- 活文档和决策记录只保留现行内容：改了就直接改写，不保留新旧对照，以前的版本查 git 历史。已完成的阶段计划、`docs/takeover/`、`balance-report-*` 是存档，不改。
- 阶段 PR 开之前先给用户审（推分支、汇报改动和验证方法），审过再开 PR。
- 小修改（文档、计划等）可以直接提交并推送到 main，不必逐次确认；阶段任务的 PR 合并、破坏性操作之前，先征得用户同意。
- commit 信息用中文简述，不加 AI 署名。
- 改战斗规则：先改 GDScript 版，`just record` 重录用例并逐条核对；规则或事件格式变了 `BattleSim.VERSION` 加一；再照着改 Rust 版的同名函数和 `VERSION`，`just rs-test` 通过，`just diff-sim` 零差异（见 `engine/README.md`）。
- 结构、约定或决策变化时，同步更新本文件。
