# PROCESS

项目重启的进度跟踪。阶段定义见 [docs/roadmap.md](docs/roadmap.md)，已拍板事项见 [docs/decisions.md](docs/decisions.md)。

## 已完成

- 接手调查（2026-11-01）：结论在 `docs/takeover/`（快照）和早期的 balance-report。
- 阶段 0：仓库初始化、协议、首次提交原样快照。
- 阶段 0.5：行为基线测试与规则修复（PR #2）；关卡复核见 `docs/design/levels.md`。
- 阶段 1：英文 id、数据外置、多语言预留、目录整理（PR #4，计划 `docs/plans/stage-1-reorg.md`）。
- 布阵互换（PR #6），规则见 `docs/design/game-design.md` 第 7 节。
- 阶段 2：战斗核心纯逻辑化、回放、无头模拟、Python 工具（PR #8、#9，计划 `docs/plans/stage-2-battle-core.md`）。
- 阶段 3 第一轮：1★/2★ 打底（PR #11 规范、#12 机制、#13 新卡，计划和执行记录 `docs/plans/stage-3-cards.md`）。
- UI 重做（issue #14，PR #15–#19，计划和执行记录 `docs/plans/ui-redesign.md`，规范 `docs/design/art-direction.md`）：字体、图标、主题、背景，卡面，图鉴，关卡选择，构筑阶段，科研模式，战斗界面，`expand` 适配。
- 战斗特效和回放节奏（issue #20，PR #21 飘字和卡面反馈、#22 动作和节奏，计划和执行记录 `docs/plans/effects-pacing.md`）。协战、神佑的规则和表现已定，等有卡用到时实现。
- 设置和存档（issue #23，PR #24，计划和执行记录 `docs/plans/settings-save.md`，存档格式 `docs/design/save-data.md`）：设置页面、存档目录 `niuma_autochess`、闯关通关记录、清除记录。
- 阶段 3 第二轮的设计（2026-11-18 定版）：3★/4★/5★ 共 60 张角色、38 件装备，结算顺序和卡面写法的规范，记录在 `docs/plans/stage-3-high-stars.md`。
- 阶段 3 第二轮开发（issue #25，PR #26–#29，计划和执行记录 `docs/plans/stage-3-high-stars-dev.md`）：结算结构改造（时点内七步、被动挂在事件上、用例迁到 `tests/cases/`），神佑、协战、免疫致命、多一次、多一轮，全部描述型特殊技能，98 张新卡（现在共 87 张角色、57 件装备），回放表现和节奏，回放时长工具 `just replay-time`。
- Rust 版结算（issue #30，PR #31–#33，计划和执行记录 `docs/plans/rust-engine.md`）：`engine/` 的核心库（和 GDScript 版逐函数对应）、命令行 `engine-cli`、Python 绑定 `autochess_engine`（`tools/` 的批量模拟默认用它）；对拍 `just diff-sim` 100 万场零差异，单线程约为 Godot 版的 130 倍；顺带收紧了卡牌数据的校验（`tests/cases/card_checks.json`）。
- 数值校正（记录 `docs/plans/balance-tuning.md`，经验 `docs/design/balance-notes.md`）：按对局阶段搜索均衡阵容，校正到"没有废卡、没有一家独大"，测试工具在 `tools/autochess_tools/balance/`（`just balance`）。
- 数值校正写进正式版（issue #36，三个 PR，计划和执行记录 `docs/plans/balance-port.md`）：新机制在 GDScript 版实现、Rust 版去掉试验开关；118 张卡的数值写进 `data/cards.json`，5 件装备改名改 id；回放的合并显示（八咫镜、两个萨满）、战前减半和致命伤害的表现；规则、决策、设计文档同步。两个关卡因此待重做。
- 平衡指标（issue #39）：只用阶段搜索，警戒线写进 `card-design.md` 第 1 节；去掉各星级有效战力的目标均值、有效战力和 1★ 基准矩阵的工具；设计表的有效战力列换成出场率。
- 阵容码（issue #44，计划和执行记录 `docs/plans/lineup-code.md`，规范 `docs/design/lineup-code.md`）：一方阵容写成一段文字（`鹦鹉+狮心 / 士兵`），读写在 `LineupCode`；共用的阵容码面板，科研模式里导出、导入；用例 `tests/cases/lineup_codes.json`。
- 经济系统的初步建立和摸底（issue #46，记录 `docs/plans/economy-survey.md`，规则和结论 `docs/design/economy.md`）：经济表 `docs/design/economic-system.xlsx`（等级、商店、利息、天赋、拍卖），估算工具 `just economy`（一套阵容的期望花费、第几回合凑齐）；用均衡阵容摸底后定了商店 4 角色 + 2 装备、升级经验 5/10/25/30/45/60。
- 按金币约束搜索阵容、卡牌觉醒的第一轮测试（issue #48，记录 `docs/plans/gold-search.md`，规则 `docs/design/awakening.md`）：期望花费的动态规划和按金币约束的爬山进了 Rust 版，搜索工具 `just balance gold`（可限时、续跑）；觉醒按"战力、基础技能、特殊技能各 ×1.5 / ×2"给每张角色定了方案（现在在 `data/awaken-templates.json`，数值在设计表的"觉醒"页），五轮测试后各回合档都有可选的觉醒牌、没有必选的。只做了 Rust 版和工具。
- 实战测试（issue #50，记录 `docs/plans/route-sim.md`，定版那一轮的报告 `docs/design/lobby-report-2026-11-29.md`）：整局模拟 `just balance lobby run / report / check`（8 人照经济表打完整局，按名次演化）；财富改成带时机的特殊技能，军团圣盾改成"受到的非战斗伤害减半"，鹦鹉、圣狮、精灵祭司的觉醒方案，商店概率，大王花、噬心药剂、精灵头纱、冲锋战鼓的数值；这一版卡牌数据定版。
- 带商店的构筑页面的样稿和交互规则（`docs/plans/shop-build-ui.md`，样稿在仓库外的 `../design-workspace/`）。
- 统一交互 1a：查看和菜单（issue #52，计划和执行记录 `docs/plans/interaction-unify.md` 第 2 节）：快看 `CardPeek`（悬停 0.15 秒、长按 0.4 秒，所有页面）、细看面板 `CardDetail`（单张、带装备钻一层、战斗中的实时状态，按钮由页面给），未知的牌，右上角的齿轮菜单 `GameMenu` 和 Esc / 返回手势，设置盖在页面上面打开，紧凑模式进菜单并记住（战斗也有），盖在页面上的一层共用 `Modal`。
- 统一交互 1b：摆阵（issue #54，计划和执行记录 `docs/plans/interaction-unify.md` 第 3 节）：拖动层 `DragLayer`（跟手的小卡、上排的大图、能放的区域写动作名、其余压暗，拖回原处、右键、Esc 取消），双击手牌和选卡区的角色上场，科研模式去掉选中卡位（选卡区右上角"我方 / 对方"，场上的卡松在空白处放回原处、拖到选卡区才移除），手牌的排法（整排缩小、叠压，带装备的后面叠着装备牌），手机的安全区 `SafeArea` 和 110 的点击范围（闯关布阵、科研模式；齿轮和左上角的返回在所有页面挪进安全区）。
- 觉醒进游戏（issue #56，计划和执行记录 `docs/plans/awakening-in-game.md`）：GDScript 版补上两次 / 两轮 / 两份（`times`）和下四位、对方前四位，`BattleSim.VERSION` 12，两种对拍零差异；觉醒牌写进 `data/awakened.json`（`just awaken` 生成，Python 测试核对），`CardDB` 认它们、`all()` 仍只有原卡；卡面的流金蒙版和金色卡名 `*`；阵容码认 `鹦鹉*`；细看面板"原版 / 觉醒后"和变了什么、Shift 快看，图鉴和选卡区的"觉醒"勾选块，科研模式的"设为觉醒版"；回放检查和 `just replay-time --awakened`。
- 整理卡牌相关的 Excel 表（2026-12-05，记录 `docs/plans/workbook-sync.md`）：设计表的角色、装备两页改成由 `just workbook` 从正式数据生成（备注和新设计手写、保留，有测试核对），出场率单独一页（定版那一轮整局模拟的数），删掉旧设计的行和草稿页，说明页、词条页重写；删掉数值试验表（要用时 `just balance sheet write` 现生成）和 `just balance usage`。
- 对局状态的纯逻辑（issue #58，计划和执行记录 `docs/plans/run-state.md`）：经济表里游戏要用的数导出到 `data/economy.json`（`just economy export`，测试核对）；牌库 `CardPool`（张数可以为负、放回先填平、这一局移除）和统一的抽取（先过滤再按剩余张数加权、权重的倍数、抽几种不同的、按权重表抽）；`RunState`：回合、金币、经验、等级、利息，商店的刷新、锁定和买，升级、卖，摆阵的全部拖放，三张合成，拿到 / 拿走 / 原地换一张牌的入口，数值的算法（改数的条目），"发生了什么"的列表，存和读；`just run-demo` 在终端里走几个回合。没有界面。
- 商店构筑页面（issue #60，PR #61、#62，计划和执行记录 `docs/plans/shop-build-dev.md`）：主菜单的"冒险（试玩）"进带商店的备战页面（商店、经济区、队列、手牌、战斗区，PC 和手机的安全区、110 的点击范围），点商店的牌买、全部拖放（含右下角卖出）、双击上场、细看面板的按钮和"已有、牌库"、三张合成、刷新、锁定、升级、整理手牌；临时对手（机器人 `RunBot`）和回合的循环；菜单里"加 50 金币"、返回主菜单先确认；合成的动画（逻辑立刻生效、动画不挡操作）和一次得到几张牌时依次飞进手牌，商店收起成细栏，概率表，PC 快捷键（F、E、D、R、Q）和按住 Tab 的提示。
- 卡图的基础版（2026-12-05，计划和每张的设计 `docs/plans/card-art.md`）：144 张卡都有了新画风的卡图（原来的 28 张旧图也重画了），透明底 512×512，只画形象、没有特效；星级靠轮廓、层次、材质和装饰拉开，装备照着来源角色画，主体的大小由脚本按星级统一，整套查过撞色。原图、提示词、清单、脚本在仓库外的 `../design-workspace/cards/`。
- [x] 冒险模式的最小可玩版本（规则 `docs/plans/adventure-mode.md` 第 2–5 节）：备战页面已经有了；后一半（对手库、选对手、卡包、生命、存档点和"重来"）先出样稿和素材（选对手、卡包、天赋的选择、生命和回合进度、输赢之后、入口；设计任务 `docs/plans/adventure-mvp-ui.md`），用户审过再写界面的开发计划。逻辑部分（流程、对手、卡包、存档、天赋）拆出来先做，计划 `docs/plans/adventure-logic.md` 已确认，issue #63，分两个 PR（先流程，再天赋）；对手库的初版已导出（`data/opponents.json`，600 套）；第一批天赋按用户桌面的草稿表 `天赋设计-v3.xlsx` 里标"第一批"的条目做。样稿按新定的规则和交互偏好改过一轮（卡包是手牌里的效果牌、点一下就选、少确认、按钮位置重排），定下来的做法写回了 `docs/plans/adventure-mvp-ui.md`，用户审过了；界面的开发计划 `docs/plans/adventure-ui-dev.md` 已确认，issue #64（分两个 PR，各跟在 #63 的两个 PR 后面）。逻辑补了一条：待选的东西没选完不能选对手。
  - [x] #63 PR 1（流程，PR #65）：回合表 `data/adventure.json`、效果牌 `data/items.json`（16 种卡包）、对手库的读取；`RunState` 的生命、效果牌（打开）、待选的队列（没选完商店用不了）、打完一场之后的事；`AdventureRun`（两个对手、选定、开战、结算、出局和通关、第 20 回合必须打赢、每个回合的结果）；`RunSave`（`run.json`、两个存档点、重来、版本核对、概要）；`just run-demo` 改成打一局冒险、`just adventure-stats`、`just opponents`。执行记录在计划末尾。
  - [x] #63 PR 2（天赋，#66）：天赋的定义 `data/talents.json`（天赋表 v3 的"第一批" 138 条，带类别）和 `TalentDB`（说明里的数是占位符，按数据填）；`RunState` 的天赋池、摆 6 张（明 3 暗 3）、删除和选；效果的引擎 `TalentEngine`（什么时候 + 做什么各一张登记表，计数和计时，统一的触发入口，一直生效的现算、不存档）；新的改数（按原价卖出、商店按高几级的概率、某一级的经验）、透支、天赋给的效果牌（快速升级、清仓）；`AdventureRun` 开局抽品质的顺序、天赋的回合摆出天赋、对手的补偿；实装表 `docs/design/talent-workbook.xlsx`（`just talents`）。执行记录在计划末尾。
  - [x] #64 3a（PR #67）：备战页面换成 `AdventureRun`（去掉 `TrialRun`）；左下角的牌子 `RunPlaque`、对手那一行 `FoeRow`、选对手的一层 `PickLayer`；效果牌的卡面（`CardFace`）、手牌里的效果牌（点一下细看、双击或拖出手牌那一排就用）、打开卡包的动画 `PackFx`、占商店位置的待选 `PendingPanel`（卡包和天赋给的几张里选 1 张、能用的选天赋）；战斗页面结束时的按钮由开战的一方给（重来、继续、结束这一局和确认）；这一局的概况 `RunStatus`、三种结算页 `RunSummary`、入口的对话框 `AdventureEntry`；素材（卡包的卡图、`just art` 的冒险图标和效果牌的卡面、红色按钮）；冒烟检查 `adventure_page_tests.gd`、手机的安全区、`adv_*` 截图。执行记录在计划末尾。
    - 审过之后的一轮（同一个分支，十件各一个提交）：手牌里带装备的角色拖起来又留在手牌里就拆开、场上的角色卸下装备、效果牌点一下细看（双击、拖出手牌那一排就用）、悬停一律是最上面那张、免费刷新的次数、对手那一行能点、输了平了多一种重来（调整阵容，回到开战前）、天赋给的拿 2 张写明、开卡包的动画（1.25 秒、没有跳变）、代码清理（`UiLabel`、`TierBadge`）。
    - 试玩后补的一处和开 PR 前的清理：连续按 E 卖手牌时下一张挪到指针下（手牌先不重新居中）；合掉三处重复（蓝底的小牌子、"回合 N/20"、写一行居中的字）。
  - [x] #64 3b：天赋的图标 `TalentBadge`（13 个类别 × 3 种品质，`just art`）和天赋卡 `TalentCard`（正面、背面）；选天赋换成天赋卡，删掉的烧散（和阵亡的卡共用 `Dissolve`）、下面那张移上来翻开；牌子上的座、PC 悬停的小牌子、概况、结算页、入口里的天赋（`AdventureRun.talent_seats`）；利息金币的两种变化（`RunState.interest_per_tier`）；天赋的说明按卡面过一遍（`just talent-fit`）。执行记录在计划末尾。

## 进行中

- [ ] 冒险的框架收尾（路线图"接下来的安排"的阶段一，做完是 0.2.0）：
  - [ ] 选天赋改成可以收起的弹窗（计划 `docs/plans/talent-popup.md`，issue #69）：开发完成，分支 `talent-popup`，等用户审（执行记录在计划末尾）。`RunState` 的待选分成天赋（排队）和牌（后来的先选），`VERSION` 4；天赋没选时别的操作照常（商店也能用），只是不能选对手、开战；选天赋的弹窗 `TalentLayer`（三张大的天赋卡、收起、自动打开、选中的飞到牌子上的座），天赋卡改成竖的、给名字留了一行；右下角的主按钮"选择天赋 / 选对手 / 开始战斗"；有东西没选完时选对手的那一层只能看；待选的牌还在商店的位置，后来的先选。
  - [ ] 用户检查界面。
  - [ ] 最简单的一次导出（Windows、macOS、Android，调试密钥，包名 `com.example.niumaautochess`）和真机测试；游戏里显示版本号。
  - [ ] 对局记录（计划 `docs/plans/run-record.md`，草稿）；读档时用数据的指纹核对。

## 待办

按 `docs/roadmap.md`"接下来的安排"的顺序：

- [ ] 阶段二 冒险的内容（0.3.0）：跟着牌走的加成（连同设计了还没实现的复杂牌一起考虑）→ 第二批天赋（要对着目标使用的效果牌、战斗力加成、种族条件、变牌；天赋表 v3 的"批次"一列）、天赋的名字、特殊事件（先对照现有天赋整理一遍）→ 调一轮（先把不合适的天赋从单人里拿掉；对手的难度梯度和奖励、天赋的数值；角色和装备尽量不动；对手按天赋的补偿现在取整后多半是 0）→ 三档难度和对手信息的遮挡；从三档难度起每局的结果记进进度存档。
- [ ] 阶段三 皮肤和解锁（0.4.0）：5★ 卡的异画、图鉴里切换、解锁的条件和奖励（和以后的局外货币用同一套"条件 → 奖励"）、玩家导入本地的皮肤、Android 的存档导入导出。卡图的特效以后再说。
- [ ] 阶段四 闯关（0.5.0）：教学关（进关先弹文字说明）；现有两关按新数值重做（猪突猛进现在无解，虎虎生风太容易；包发给别人之前先把无解的拿掉）；关卡设计的方案、流程和工具，顺手做几个解谜关。
- [ ] 阶段五 基础音效（0.6.0）。
- [ ] 之后：挑战模式、局外货币和抽奖；阶段 6 线下对战（多人里没选的天赋带过战斗：故意拖着不选的问题到时定，准备之前必须选完，或者超时随机帮选）；阶段 7 AI 与平衡工具。

## 留着的问题

- 整局模拟留下的：5★ 装备集中、没人用的那批牌、盾和大当不了主体系（先给真人试玩）；存钱走不通、到 7 级的人少、财富和天赋的配合（和天赋系统一起重测）；统一阶段搜索、按金币搜索、整局模拟的流程和标准。
- 估算工具和整局模拟还没跟上游戏里的两处规则（一次买一整级经验、某个星级抽空后其余按比例放大），重测时统一（`docs/design/economy.md` 第 4 节）。
- 对局状态：`RunState.from_dict` 本身不核对版本号（冒险模式的存档由 `RunSave` 核对）。
- 手机上别的页面（图鉴、关卡选择、战斗、设置、主菜单）的点击范围和安全区：只挪了齿轮和左上角的返回（图鉴连侧栏一起），其余的等各页面下次改动时按 `art-direction.md` 5.1 核对。
- 之后再定：构筑阶段的拖放反馈。Android 包名定为 `com.example.niumaautochess`（导出预设里还是旧的占位名，第一次导出时改；调试密钥要备份，见 `docs/design/save-data.md`）。
- 测试退出时有泄漏警告（1 个 CanvasItem 的 RID、2 个对象），main 上一直有，还没查。
- 备选工具（用户需要时再做）：设计表导入脚本（"设计中"的行 → `data/cards.json` + 中文名）。
- 暂缓：测试、实验、报告、数值记录的存储约定，等卡牌形成较平衡稳定的完整版本后再单独讨论（方向：回归测试精简、可复用的实验进 git、原始输出不进 git、报告只在做决定时写）。
