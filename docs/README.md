# 文档索引

| 文档 | 内容 | 类型 |
|---|---|---|
| [decisions.md](decisions.md) | 已拍板的决定 | 活文档 |
| [roadmap.md](roadmap.md) | 各阶段计划与功能待办 | 活文档 |
| [design/game-design.md](design/game-design.md) | 游戏设计总纲：大毒盾、种族定位、平衡原则、冒险的设计理念、模式 | 活文档 |
| [design/adventure.md](design/adventure.md) | 冒险模式的规则：一局、对手、效果牌、天赋、加成、事件、存档点和重来、对局记录（草稿，等用户定稿） | 活文档 |
| [design/battle-rules.md](design/battle-rules.md) | 战斗规则规范：术语、卡牌和装备、流程、时点内的结算、伤害、技能一览、卡面文字（含待实现标记） | 活文档 |
| [design/card-design.md](design/card-design.md) | 卡牌数值：平衡的验收标准、建模方法、装备衍生 | 活文档 |
| [design/levels.md](design/levels.md) | 现有关卡的数据与解（两关都待重做） | 活文档 |
| [design/art-direction.md](design/art-direction.md) | 美术与界面规范：画风、卡面、各界面布局、控件、素材生成 | 活文档 |
| [design/save-data.md](design/save-data.md) | 存档：位置、文件、字段、版本和升级规则 | 活文档 |
| [design/lineup-code.md](design/lineup-code.md) | 阵容码：一方阵容的文字写法、导入的规则、面板 | 活文档 |
| [design/economy.md](design/economy.md) | 经济系统：等级、商店、利息、天赋、拍卖的规则，估算的方法和现在的结论 | 活文档 |
| [design/economic-system.xlsx](design/economic-system.xlsx) | 经济表：经济规则的全部数字，估算工具直接读它 | 设计表，经济规则以它为准 |
| [design/economy-report-2026-11-29.html](design/economy-report-2026-11-29.html) | 均衡阵容的价格和成型回合（一页图表），按现在的经济表；`2026-11-25` 是定商店格子数和升级经验时的那一版 | 快照，带时效 |
| [design/awakening.md](design/awakening.md) | 卡牌觉醒：合成的规则、觉醒后怎么变强（战力、基础技能、特殊技能各 ×1.5 / ×2）、定方案的原则、实现的现状（觉醒牌的数据、游戏里哪里有） | 活文档 |
| [design/gold-report-2026-11-26.html](design/gold-report-2026-11-26.html) | 按金币约束搜索的结果：各回合档每张卡普通、觉醒的出场率和带卡得分（一页趋势图） | 快照，带时效 |
| [design/lobby-report-2026-11-29.md](design/lobby-report-2026-11-29.md) | 整局模拟定版那一轮的报告：节奏、各回合的等级和金币、每张牌的出场率和名次、各类玩法、环境里的几套阵容（做法和怎么读见 [plans/route-sim.md](plans/route-sim.md)） | 快照，带时效 |
| [design/card-workbook.xlsx](design/card-workbook.xlsx) | 卡牌设计表：全部角色和装备（`just workbook` 从正式数据生成，备注和新设计手写）、各角色觉醒后的数值（"觉醒"页，`just awaken` 生成）、定版那一轮整局模拟的出场率、词条 | 设计草稿，正式数据以 `data/cards.json` 为准 |
| [design/talent-workbook.xlsx](design/talent-workbook.xlsx) | 天赋的实装表：已实装的每条天赋（编号、类别、阶段、品质、说明、草稿编号、效果的写法），`just talents` 从 `data/talents.json` 生成 | 生成的，正式数据以 `data/talents.json` 为准 |
| [design/balance-notes.md](design/balance-notes.md) | 调数值的经验：怎么读数据、时机、体系和辅助卡、强卡和克制、调整的方法 | 活文档 |
| [design/balance-report-*](design/) | 模拟实验报告；`2026-11-22` 是数值校正收尾版的全阶段结果（`.html` 是趋势图） | 快照，带时效 |
| [takeover/](takeover/README.md) | 接手调查：Godot 现状、旧 Python 脚本、桌游资料、素材库 | 快照，不再更新 |

项目根目录还有 [AGENTS.md](../AGENTS.md)（给 AI 代理的项目概览）和 [PROCESS.md](../PROCESS.md)（进度）；数据格式见 [data/README.md](../data/README.md)；Rust 版结算见 [engine/README.md](../engine/README.md)。

## 计划（`plans/`）

每个阶段开工前写一份，做完补上执行记录，之后就是存档、不再改；现行的规则和规范以上面的活文档为准。

**还在用的**

| 计划 | 内容 |
|---|---|
| [adventure-mode.md](plans/adventure-mode.md) | 冒险模式的规则（讨论稿）、存档点、分步、给后面留的余地、排除掉的方案；做的过程中直接改 |
| [adventure-logic.md](plans/adventure-logic.md) | 冒险模式最小可玩版本的逻辑部分：回合表、对手库、卡包、待选的队列、效果牌、生命、存档、天赋（已确认，#63，开发中；执行记录在第 9 节） |
| [adventure-mvp-ui.md](plans/adventure-mvp-ui.md) | 冒险模式最小可玩版本的样稿和素材：定下来的交互、按钮位置、各页面的做法（样稿在仓库外） |
| [adventure-ui-dev.md](plans/adventure-ui-dev.md) | 冒险模式最小可玩版本界面的开发计划：组件、备战和战斗页面的改动、素材、两个 PR（已完成，#64） |
| [talent-popup.md](plans/talent-popup.md) | 选天赋改成可以收起的弹窗，待选的天赋和牌分开管（已完成，#69，PR #70；执行记录在第 9 节） |
| [card-tags.md](plans/card-tags.md) | 加成的标签：牌能带标签、全队的加成、第二批天赋里用到它的 16 条（#74，执行记录在末尾） |
| [target-items.md](plans/target-items.md) | 对着目标用的效果牌（复制、变牌、打标签）和成长装备，24 条天赋（#76，执行记录在末尾） |
| [events.md](plans/events.md) | 特殊事件：七个事件怎么走、哪些能放弃、存档、精英（做完了，#78，执行记录在末尾） |
| [debug-tools.md](plans/debug-tools.md) | 调试工具：开发模式的开关、调试控制台、从对局记录的某一回合接着打、构造对局的命令（做完了，#81，执行记录在末尾） |
| [cleanup.md](plans/cleanup.md) | 系统性的审查和清理：死代码、重复的写法、大文件的拆分、别扭的实现，文档按理念、规则、来由三层整理和归档（已确认，#85） |
| [run-record.md](plans/run-record.md) | 冒险模式的对局记录（格式、版本、保存）、主菜单的单人模式、对局记录的页面（已确认，#71） |
| [shop-build-ui.md](plans/shop-build-ui.md) | 带商店的备战页面的交互规则（现行，页面的样子以 `art-direction.md` 5.11 为准） |
| [interaction-unify.md](plans/interaction-unify.md) | 各模式统一的查看、点击和摆阵的规则（现行）和执行记录 |

**存档**（按时间）

| 计划 | 内容 |
|---|---|
| [stage-0.5-baseline.md](plans/stage-0.5-baseline.md) | 阶段 0.5：行为基线测试和规则修复 |
| [stage-1-reorg.md](plans/stage-1-reorg.md) | 阶段 1：英文 id、数据外置、目录整理 |
| [stage-2-battle-core.md](plans/stage-2-battle-core.md) | 阶段 2：战斗核心纯逻辑化、回放、无头模拟 |
| [stage-3-cards.md](plans/stage-3-cards.md) | 阶段 3 第一轮：1★/2★ 的规范、机制、新卡 |
| [ui-redesign.md](plans/ui-redesign.md) | UI 重做 |
| [effects-pacing.md](plans/effects-pacing.md) | 战斗特效和回放节奏 |
| [settings-save.md](plans/settings-save.md) | 设置和存档 |
| [stage-3-high-stars.md](plans/stage-3-high-stars.md)、[stage-3-high-stars-dev.md](plans/stage-3-high-stars-dev.md) | 3★/4★/5★ 的设计和开发 |
| [rust-engine.md](plans/rust-engine.md) | Rust 版结算 |
| [balance-tuning.md](plans/balance-tuning.md)、[balance-port.md](plans/balance-port.md) | 数值校正，和把结果写进正式版 |
| [lineup-code.md](plans/lineup-code.md) | 阵容码 |
| [economy-survey.md](plans/economy-survey.md) | 经济系统的建立和摸底 |
| [gold-search.md](plans/gold-search.md) | 按金币约束搜索阵容、觉醒的第一轮测试 |
| [route-sim.md](plans/route-sim.md) | 实战测试（整局模拟），卡牌数据定版 |
| [awakening-in-game.md](plans/awakening-in-game.md) | 觉醒进游戏 |
| [workbook-sync.md](plans/workbook-sync.md) | 整理卡牌相关的 Excel 表 |
| [run-state.md](plans/run-state.md) | 对局状态的纯逻辑、牌库和抽取 |
| [shop-build-dev.md](plans/shop-build-dev.md) | 带商店的备战页面的开发 |
| [card-art.md](plans/card-art.md) | 卡图的基础版：计划、每张的设计、踩过的坑 |
