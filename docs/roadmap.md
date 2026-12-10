# 路线图

> 活文档，随项目推进更新。当前进度见 [../PROCESS.md](../PROCESS.md)，已拍板事项见 [decisions.md](decisions.md)。
> 每个阶段开始前，在 `docs/plans/` 写计划给用户过目，确认后开 issue，在分支上开发，通过 PR 合并；小修改直接提交到 main。

## 已完成

| 阶段 | 内容 | 详情 |
|---|---|---|
| 0 仓库初始化 | 公开仓库、协议文件、README | `decisions.md`"仓库"一节 |
| 0.5 行为基线 | 基线测试（战斗用例、冒烟流程），已确认的规则 bug 修复，关卡全部解作为基线 | [tests/README.md](../tests/README.md)、[design/levels.md](design/levels.md) |
| 1 规范整理 | 英文 id、数据外置到 `data/`、翻译表 `i18n/`、目录按场景分组 | [plans/stage-1-reorg.md](plans/stage-1-reorg.md) |
| 2 战斗核心 | 纯逻辑 `BattleSim` + 事件日志，战斗场景按日志回放；无头模拟 `cli/sim.gd`；Python 平衡工具 `tools/` | [plans/stage-2-battle-core.md](plans/stage-2-battle-core.md)、[design/battle-rules.md](design/battle-rules.md) |
| UI 重做 | 玩法和结算不变，重做卡面、各界面、控件、背景、字体、图标；画布宽随屏幕（`expand`） | [plans/ui-redesign.md](plans/ui-redesign.md)、[design/art-direction.md](design/art-direction.md) |
| 战斗特效和回放节奏 | 四类飘字，发动者和作用对象的表现，每拍约 0.85 秒的节奏，交战撞击，阵亡烧散，庇护保护罩，战前光圈；随机对局平均从约 75 秒降到约 49 秒 | [plans/effects-pacing.md](plans/effects-pacing.md)、[design/art-direction.md](design/art-direction.md) |
| 设置和存档 | 设置页面（默认速度、默认紧凑模式、存档位置、清除闯关记录），存档目录 `niuma_autochess`，闯关的通关记录 | [plans/settings-save.md](plans/settings-save.md)、[design/save-data.md](design/save-data.md) |

## 接下来的安排（0.x 版本）

版本号从 0.1.0 起，每个阶段性成果加中间一位，中间的试玩包加最后一位，设置页面显示。一直是 0.x：只给自己和极少数内部的人测试，不做签名；别的模式（挑战、局外货币、对战）也在 0.x 里接着做。各阶段的细节在下面"阶段 4""阶段 5"和"功能待办"里。

| 顺序 | 内容 | 版本 |
|---|---|---|
| 一 冒险的框架 | 选天赋改成可以收起的弹窗（天赋没选时别的操作照常，只是不能选对手、开战；待选的牌后来的先选）；用户检查界面；读档时核对卡、天赋、效果牌都还认得；对局记录；主菜单的单人模式 | 0.2.0 |
| 二 冒险的内容 | 加成的标签（牌上的标签、全队的加成，第二批里战斗力加成、种族条件的 16 条天赋，#74）→ 对着目标用的效果牌、成长装备（13 种效果牌、全场进化、手里的牌每回合变，第二批里的 24 条天赋，#76）→ 特殊事件（七个事件、精英、战斗结束时的触发，#78）→ 调试工具（开发模式、调试控制台、从对局记录接着打、构造对局，#81）→ 第二批的其余天赋、天赋的名字 → 系统性的审查和清理（代码和文档）→ 调一轮（见下）→ 三档难度和对手信息的遮挡；从三档难度起每局的结果记进进度存档 | 0.3.0 |
| 三 皮肤和解锁 | 5★ 卡的异画，图鉴里切换，换了就替换所有地方的原版卡图；解锁的条件和奖励；玩家导入本地的皮肤；Android 的存档导入导出 | 0.4.0 |
| 四 闯关 | 教学关（进关先弹一段文字说明）；现有两关重做；关卡设计的方案、流程和工具，顺手做几个解谜关（大量关卡留到正式版之前） | 0.5.0 |
| 五 基础音效 | 按钮、买卖、合成、战斗这几类，之后再完善 | 0.6.0 |
| 之后 | 挑战模式、局外货币和抽奖（高难度单人的深度）；线下对战；AI | |

**导出**：最简单的一次导出（Windows、macOS、Android，调试密钥）和真机测试先不急，功能再完善一些再做，时间到时定。

**调一轮怎么调**（阶段二）：内容（加成、第二批天赋、事件）都做出来之后再调，把事件算进去。先把不合适的天赋从单人里拿掉；主要调对手的难度梯度和奖励，让不同打法的节奏都顺；天赋的数值跟着调；角色和装备尽量不动；每回合的金币、利息、升级花费、商店概率不优先动，到时看情况。依据是用户的试玩和对局记录（机器人打得太弱，照它定的回合表对真人偏容易）。

**对局记录**（阶段一做，格式一开始定好）：每局存一个文件，尽量详细：各种版本号、种子和设定、每回合的概要、每一步操作、每回合开始时的状态、战斗的阵容和结果、重来的次数。用来分析难度、回放和复盘、以后训练 AI，玩家之间也能互相分享。同一个版本可以原样重演，版本不同只能看。游戏里有对局记录的列表和一局的页面（每回合的对手、阵容、结果，看战斗、分享），从主菜单的单人模式进。

**衍生卡**（天赋等额外塞给玩家、商店里不卖的牌）：没有卡图之前先空着（卡面显示种族图标），有文字就能用，卡图以后补。

## 阶段 3：卡牌补全

1. **第一轮：1★/2★ 打底**（已完成，[plans/stage-3-cards.md](plans/stage-3-cards.md)）：统一规范（术语、显示顺序、格子模型）→ 新机制（支援、唤醒、条件触发、财富只做特效）→ 新卡（卡图先用占位图）。
2. **3★/4★/5★**（已完成）：设计见 [plans/stage-3-high-stars.md](plans/stage-3-high-stars.md)（60 张角色、38 件装备），开发分四批，记录见 [plans/stage-3-high-stars-dev.md](plans/stage-3-high-stars-dev.md)。
3. **卡图**（基础版已完成，[plans/card-art.md](plans/card-art.md)）：144 张都有了新画风的卡图，只画形象；特效、每张卡的变体以后单独做。
4. **高性能版和强度测试**：Rust 版结算已完成（[plans/rust-engine.md](plans/rust-engine.md)，和 GDScript 版用同一份卡牌数据和用例、对拍零差异，Python 通过绑定调用）；数值校正已做完一轮（[plans/balance-tuning.md](plans/balance-tuning.md)：按对局阶段搜索均衡阵容）；校正的结果（新机制、数据、回放表现）已经写进正式版（[plans/balance-port.md](plans/balance-port.md)）；平衡指标只用阶段搜索，警戒线见 [design/card-design.md](design/card-design.md) 第 1 节；整局模拟之后卡牌数据定版（[plans/route-sim.md](plans/route-sim.md)）。

## 阶段 4：闯关模式

- 只用裸卡和装备，不含羁绊、升星、经济。
- **教学关**：每个词条一关，循序渐进；进关先弹一段文字说明这一关要告诉玩家什么，玩家简单试几下就能过。冒险模式不另做教学（和别的自走棋差不多）。
- **解谜关**（先做几个，把设计方案、流程和工具搭出来；大量关卡留到正式版之前的收尾，免得数值再调）：先定名字或敌方阵容，估算我方可用卡，用工具验证通过率，再微调；报告通过率和解的数量。
- **现有两关待重做**：数值校正后猪突猛进无解、虎虎生风有 77 个解（[design/levels.md](design/levels.md)）。
- 关卡描述、提示、评价，解锁（通关记录已经有了）。

## 阶段 5：冒险模式

单人，20 回合的一局：每回合备战（商店、买卖、升级、摆阵），两个对手选一个，赢了开卡包，输了扣生命；中间有天赋和特殊事件。规则见 [plans/adventure-mode.md](plans/adventure-mode.md)（讨论稿，数值是初值），分五步做：

| 步 | 内容 | 状态 |
|---|---|---|
| 1 | 对局状态的纯逻辑、觉醒进游戏 | 已完成（[plans/run-state.md](plans/run-state.md)、[plans/awakening-in-game.md](plans/awakening-in-game.md)） |
| 2 | 最小可玩版本：带商店的备战页面、20 回合的流程、对手库、两个对手选一个、卡包、生命、存档点和"重来" | 备战页面已完成（[plans/shop-build-dev.md](plans/shop-build-dev.md)）；样稿和素材已出（[plans/adventure-mvp-ui.md](plans/adventure-mvp-ui.md)），逻辑部分（[plans/adventure-logic.md](plans/adventure-logic.md)，#63）已完成（对手、卡包、生命、存档和重来、第一批天赋）；界面（[plans/adventure-ui-dev.md](plans/adventure-ui-dev.md)，#64）已完成：3a（完整的一局）、3b（天赋卡、图标、牌子和概况里的天赋、利息金币的变化） |
| 3 | 内容：跟着牌走的加成、第二批天赋、特殊事件，调一轮 | |
| 4 | 三档难度和对手信息的遮挡 | |
| 5 | 挑战模式；局外货币、抽奖（和皮肤的解锁用同一套"条件 → 奖励"） | 排在皮肤、闯关、音效之后 |

之前做的准备：经济规则的设计和估算（[design/economy.md](design/economy.md)，表格 `design/economic-system.xlsx`）、按金币约束的阵容搜索和觉醒的方案（[plans/gold-search.md](plans/gold-search.md)，规则 [design/awakening.md](design/awakening.md)）、整局模拟（[plans/route-sim.md](plans/route-sim.md)）、各模式统一的查看和摆阵（[plans/interaction-unify.md](plans/interaction-unify.md)）、备战页面的交互规则（[plans/shop-build-ui.md](plans/shop-build-ui.md)）。

- 财富在结算里已经给出双方各得的数，游戏里还只有特效，金币等接进对局状态。
- 羁绊暂不做。

## 阶段 6：线下对战（局域网）

多人两两对战，期间构筑。用 Godot 高层多人 API（ENet），由主机做权威。战斗是确定性的，可以只同步阵容，各端本地模拟。

## 阶段 7：AI 与平衡工具

- AI 玩家：启发式 AI → 强化学习（需要高吞吐模拟器和 gym 风格接口）→ 接入大模型 API 模拟玩家。
- 平衡工具：卡牌胜率、出场率、阵容搜索。

## 功能待办（不排阶段）

- **构筑阶段的拖放反馈**：之后再定。
- **Android 的存档导入导出**：存档在应用内部，玩家拿不到，换机或备份时需要。
- **阵容码**（规范 [design/lineup-code.md](design/lineup-code.md)）：科研模式已能导出、导入；以后关卡布阵页、冒险、对战的阵容编辑处挂同一个面板，只开导出；阵容保存也用同一套写法。
- **重播**：
  - 闯关等单机模式可以重看战斗；
  - 冒险模式的回放从对局记录出（见上面"接下来的安排"）；
  - 存阵容并带版本号，版本不一致就不播放；需要时也可以存事件日志；
  - 阶段 2 的回放就是基础。

## 平台：移动端优先，兼顾 PC

- **已定**：
  - 卡面布局、看卡方式、屏幕比例适配已在 UI 重做里完成（[design/art-direction.md](design/art-direction.md)）；
  - 渲染器暂不换；
  - iOS 到联机阶段再说。
- **开发方式**：日常在 PC 上开发调试，定期真机测试；尽早建好 PC 导出预设，两端都保持可构建。
- **开发环境跨平台**（目前只在 macOS 开发，换平台时处理）：
  - `justfile` 里 Godot 的默认路径是 macOS 的 app 路径。其他系统要设环境变量 `GODOT`，或者改成按 `os()` 选默认值，比如在 PATH 里找 `godot`；
  - `timeout` 是 GNU 命令，Windows 没有（cmd 的 `timeout` 是"等待几秒"，含义完全不同）。战斗必然结束（B7 已修），这层外层超时可以去掉；
  - just 在 Windows 上默认用 sh 执行，需要 Git Bash，或者在 justfile 里设置 `windows-shell`；
  - Windows 要用 Godot 的 `_console.exe` 版本，终端里才能看到输出。
- **以后要处理**：
  - Android 加网络权限；
  - iOS 局域网广播可能要额外申请权限，备选方案是手动输入 IP 或扫码连接。
