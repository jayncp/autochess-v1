# PROCESS

进度：做完了什么、正在做什么、留着的问题。接下来的安排见 [docs/roadmap.md](docs/roadmap.md)，决定的来由见 [docs/decisions.md](docs/decisions.md)。

## 已完成

按时间（2026 年）。每一件的做法、过程和验证在它的计划的执行记录里。

| 阶段 | 做了什么 | 计划和执行记录 | issue、PR |
|---|---|---|---|
| 接手调查（11-01） | Godot 项目、旧 Python 脚本、桌游资料、素材库的现状 | `docs/takeover/`（快照） |  |
| 阶段 0 仓库初始化 | 公开仓库、协议、首次提交原样快照 |  |  |
| 阶段 0.5 行为基线 | 基线测试（战斗用例、冒烟流程），已确认的规则 bug 修复，关卡复核 | `docs/plans/archive/stage-0.5-baseline.md` | PR #2 |
| 阶段 1 规范整理 | 英文 id、数据外置到 `data/`、翻译表 `i18n/`、目录整理 | `docs/plans/archive/stage-1-reorg.md` | #3，PR #4 |
| 布阵互换 | 布阵的拖放规则（合并、换装备、互换、手牌占位） |  | PR #6 |
| 阶段 2 战斗核心 | 纯逻辑的 `BattleSim` 和事件日志、按日志回放、无头模拟、Python 工具 | `docs/plans/archive/stage-2-battle-core.md` | #7，PR #8、#9 |
| 阶段 3 第一轮 | 1★/2★ 的规范、机制、新卡 | `docs/plans/archive/stage-3-cards.md` | #10，PR #11–#13 |
| UI 重做 | 字体、图标、主题、背景，卡面和各页面，画布宽随屏幕 | `docs/plans/archive/ui-redesign.md` | #14，PR #15–#19 |
| 战斗特效和回放节奏 | 飘字、卡面反馈、动作和节奏、阵亡烧散 | `docs/plans/archive/effects-pacing.md` | #20，PR #21、#22 |
| 设置和存档 | 设置页面、存档目录 `niuma_autochess`、闯关的通关记录 | `docs/plans/archive/settings-save.md` | #23，PR #24 |
| 阶段 3 第二轮 | 3★/4★/5★ 的设计（60 张角色、38 件装备）和开发：结算结构改造、新机制、98 张新卡、回放的表现 | `docs/plans/archive/stage-3-high-stars.md`、`docs/plans/archive/stage-3-high-stars-dev.md` | #25，PR #26–#29 |
| Rust 版结算 | 核心库、命令行、Python 绑定，对拍零差异 | `docs/plans/archive/rust-engine.md` | #30，PR #31–#33 |
| 数值校正 | 按对局阶段搜索均衡阵容，没有废卡、没有一家独大 | `docs/plans/archive/balance-tuning.md` |  |
| 数值校正写进正式版 | 新机制、118 张卡的数值、回放的合并显示 | `docs/plans/archive/balance-port.md` | #36 |
| 平衡指标 | 只用阶段搜索，警戒线写进 `docs/design/card-design.md` 第 1 节 |  | #39 |
| 阵容码 | 一方阵容的文字写法，科研模式里导出、导入 | `docs/plans/archive/lineup-code.md` | #44 |
| 经济系统的建立和摸底 | 经济表、估算工具 `just economy`，定了商店格子数和升级经验 | `docs/plans/archive/economy-survey.md` | #46 |
| 按金币约束的搜索、觉醒的第一轮测试 | Rust 版的期望花费和爬山，`just balance gold`，各角色的觉醒方案 | `docs/plans/archive/gold-search.md` | #48 |
| 实战测试（整局模拟） | 8 人打完整局的模拟，财富和几张卡的调整，卡牌数据定版 | `docs/plans/archive/route-sim.md` | #50 |
| 带商店的备战页面的样稿 | 交互规则和样稿（仓库外的 `../design-workspace/`） | `docs/plans/archive/shop-build-ui.md` |  |
| 统一交互 1a、1b | 快看、细看面板、齿轮菜单和返回；拖动层、双击、手牌的排法、手机的安全区 | `docs/plans/archive/interaction-unify.md` | #52、#54 |
| 觉醒进游戏 | GDScript 版的两次、两轮、两份，觉醒牌的数据、卡面、阵容码、细看面板 | `docs/plans/archive/awakening-in-game.md` | #56 |
| 整理卡牌相关的 Excel 表 | 设计表的角色、装备两页由 `just workbook` 生成 | `docs/plans/archive/workbook-sync.md` |  |
| 对局状态的纯逻辑 | `data/economy.json`、牌库和抽取、`RunState` | `docs/plans/archive/run-state.md` | #58 |
| 商店的备战页面 | 带商店的备战页面、合成的动画、收起的细栏、概率表、快捷键 | `docs/plans/archive/shop-build-dev.md` | #60，PR #61、#62 |
| 卡图的基础版 | 144 张卡的新画风卡图 | `docs/plans/archive/card-art.md` |  |
| 冒险的最小可玩版本 | 规则（讨论稿）、样稿和素材；逻辑（流程、对手、卡包、存档和重来、第一批天赋）；界面（一局的流程、天赋卡和图标） | `docs/plans/archive/adventure-mode.md`、`docs/plans/archive/adventure-mvp-ui.md`、`docs/plans/archive/adventure-logic.md`、`docs/plans/archive/adventure-ui-dev.md` | #63（PR #65、#66），#64（PR #67、#68） |
| 选天赋的弹窗（0.2.0） | 可以收起的弹窗，待选的天赋和牌分开管 | `docs/plans/archive/talent-popup.md` | #69，PR #70 |
| 对局记录和单人模式（0.2.0，tag `v0.2.0`） | 游戏版本和数据指纹、记录器、读档的宽松规则；主菜单五项、单人模式的选择框、对局记录的页面 | `docs/plans/archive/run-record.md` | #71，PR #72、#73 |
| 加成的标签 | 牌带着加成的标签、全队的加成、第二批里的 16 条天赋 | `docs/plans/archive/card-tags.md` | #74，PR #75 |
| 对着目标用的效果牌 | 13 种效果牌、成长装备、效果牌能卖出、第二批里的 24 条天赋 | `docs/plans/archive/target-items.md` | #76，PR #77 |
| 选定天赋之后存档 | 选定天赋做成之后存一次，"在这一刻存一次"的入口 |  | PR #79 |
| 特殊事件 | 七个事件、可以收起的弹窗、精英、战斗结束时的触发、额外的天赋 | `docs/plans/archive/events.md` | #78，PR #80 |
| 调试工具 | 开发模式、调试控制台、从对局记录接着打、构造对局 | `docs/plans/archive/debug-tools.md` | #81，PR #82 |
| 界面的小优化 | 收起商店下面的"调试"、选的面板的搜索框、待选的牌拖到场上、小头像点开细看、头像的流金、对局记录里的天赋和事件 | （做法在 issue 里） | #83，PR #84 |
| 系统性的审查和清理 | 核心逻辑、界面、测试和工具、文档四块：死代码、重复的写法、大文件拆分；文档按理念、规则、来由三层整理，做完的计划归档 | `docs/plans/archive/cleanup.md` | #85，PR #86、#87、#88、#89 |
| 界面的小修 | 商店牌的"▮B/C"跟着现在的张数变；带装备的角色拖到手牌那一排写"拆开放回手牌"；科研模式选卡区右键打开的面板也能双击上场（右键同点一下）；关卡选择、设置的返回离左边 25，和齿轮对齐 | （做法在 issue 里） | #90，PR #91 |

## 进行中

- [ ] 对手和奖励的模型。起因是用户两局实机记录：前期和中期没有压力、后期对手库不够强、资源过于丰富。
  - 模拟（做完，`docs/plans/opponent-model.md`，#92，PR #93）：按真实规则打的模拟定出每回合弱、强对手的强度分、强对手的金币、卡包的档、精英、三档难度的参数；每回合 10 金币不动，角色和装备都按原价卖。对手池和曲线在 `tools/balance/adventure/`。
  - 进游戏（`docs/plans/opponent-model-dev.md`）：两个 PR。第一个（#94，PR #96，已合并）：按强度分抽对手、强对手的金币、卡包的表和高级装备包、精英、原价卖出，顺带的存档清理；用户试玩简单难度。第二个（#95，PR #97，已合并）：三档难度（生命、对手的上调）、对手信息的遮挡（抽对手时定下看法，选对手的一层和对手那一行按看法画，对局记录标当时的看法）、选难度的一层和解锁、每一档的战绩记进进度存档；用户三档各打一局。
  - 对手池扩充（PR #98）：多跑的对局、变异、12 个主题（种族和体系），对手库 1.56 万套，每回合弱、强对手各约 300 套可抽；中等、困难的上调改成 0.25、0.35。
- [ ] 用户整体试玩（用调试工具，问题先攒着，随时讨论）：四个事件回合各选一次、七个事件都见过（调试控制台的"指定下一个事件"）；额外的天赋（"给一条天赋"，或选到 t132、t133）；每种效果牌各用一次（"拿一张效果牌"）。

## 待办

按 `docs/roadmap.md`"接下来的安排"的顺序，下一步是阶段二剩下的：第二批的其余天赋（天赋表 v3 的"批次"一列）、天赋的名字 → 调一轮。

## 留着的问题

- 调一轮时看的数值：中等、困难的 `harder`（0.25、0.35，对手池扩充之后复核过）是按模拟定的旋钮，试玩后调（每 0.1 通关率动 4 个点上下，一次动 0.05）；困难的三种看法是按"遮一半"粗略模拟的，试玩看是不是一样难；对手按天赋的补偿关掉了（`talent_comp` 是 0），天赋选得好通关率就高，看天赋之间的强弱；成长装备 I 相对"每回合开始时上场的角色永久 +1"偏弱（占装备位、盖掉特殊技能）；随机进化对觉醒的角色（觉醒 3★ 直接变觉醒 4★）价值很高；基础技能的加成不管装备给的技能（用户定的，试玩觉得别扭再议）。
- 整局模拟留下的：5★ 装备集中、没人用的那批牌、盾和大当不了主体系（先给真人试玩）；存钱走不通、到 7 级的人少、财富和天赋的配合（和天赋系统一起重测）；统一阶段搜索、按金币搜索、整局模拟的流程和标准。
- 估算工具和整局模拟还没跟上游戏的地方，重测时统一：一次买一整级经验（改完重新标定各回合的预算）；某个星级抽空后其余按比例放大（工具里那一格空着，只在牌库快抽空时有差别）；拍卖的竞价、非金币的天赋还没进估算和整局模拟。
- 对局状态：`RunStateCodec.from_dict` 本身不核对版本号（冒险模式的存档由 `RunSave` 核对）。
- 游戏里的机器人（`RunBot`）打不动新的曲线：不重来，第 4 回合起一直停在 3 级、5 个人，手里攒着 30–60 金币，阵容的强度分每回合只涨 0.5 上下，第 6 回合起比弱对手低 2 分以上，`just adventure-stats` 全部在第 13 回合之前出局（#94 时量过：各回合的胜率和强度分差算出来的对得上，对手库的尺度没问题）。它现在只能看前 5 回合的形状；要让统计有用，得照模拟的机器人改升级、花钱和站位。
- 效果牌的种类（`pack`、`level`、`target`）在 `ItemDB.problems`、`RunState.can_use`、`use` 三处各写一遍分支：再加种类时改成登记表（#85 定的）。
- 手机上别的页面（图鉴、关卡选择、战斗、设置、主菜单）的点击范围和安全区：只挪了齿轮和左上角的返回（图鉴连侧栏一起），左上角的返回、战斗的速度和跳过的点击范围还不是 110，其余的等各页面下次改动时按 `docs/design/ui.md` 第 2 节核对。
- 之后再定：构筑阶段的拖放反馈。Android 包名定为 `com.example.niumaautochess`（导出预设里还是旧的占位名，第一次导出时改；调试密钥要备份，见 `docs/design/save-data.md`）。
- 测试退出时有泄漏警告（1 个 CanvasItem 的 RID、2 个对象），main 上一直有，还没查。
- 备选工具（用户需要时再做）：设计表导入脚本（"设计中"的行 → `data/cards.json` + 中文名）。
- 暂缓：测试、实验、报告、数值记录的存储约定，等卡牌形成较平衡稳定的完整版本后再单独讨论（方向：回归测试精简、可复用的实验进 git、原始输出不进 git、报告只在做决定时写）。
