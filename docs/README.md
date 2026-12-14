# 文档索引

规则以设计文档为准，来由看决策记录：设计文档按三层分工（理念、规则、来由），同一件事只在一处写全，别处指过去。活文档只写现行的内容，改了就直接改写；存档不再更新。

项目根目录还有 [AGENTS.md](../AGENTS.md)（给 AI 代理的项目概览）和 [PROCESS.md](../PROCESS.md)（进度）。

## 设计文档

| 层 | 文档 | 内容 |
|---|---|---|
| 理念 | [design/game-design.md](design/game-design.md) | 总纲：大毒盾、种族定位、平衡原则、卡牌与装备、冒险的设计理念、模式 |
| 规则 | [design/battle-rules.md](design/battle-rules.md) | 战斗：术语、卡牌和装备、流程、时点内的结算、伤害、技能、卡面文字、事件日志 |
| 规则 | [design/adventure.md](design/adventure.md) | 冒险模式：一局、经济、对手、效果牌、天赋、加成、特殊事件、生命、存档点和重来、对局记录，以后的内容 |
| 规则 | [design/economy.md](design/economy.md) | 经济系统：等级、商店、牌库、利息、天赋、拍卖的规则，估算的方法；数字在 [design/economic-system.xlsx](design/economic-system.xlsx)（经济规则以它为准） |
| 规则 | [design/awakening.md](design/awakening.md) | 卡牌觉醒：合成的规则、觉醒后怎么变强、定方案的原则 |
| 规则 | [design/lineup-code.md](design/lineup-code.md) | 阵容码：写法、导入的规则、面板 |
| 规则 | [design/save-data.md](design/save-data.md) | 存档和对局记录：位置、文件、字段、版本和升级规则 |
| 来由 | [decisions.md](decisions.md) | 决策记录：定了什么、为什么，按主题分组 |

数值和平衡（活文档）：

| 文档 | 内容 |
|---|---|
| [design/card-design.md](design/card-design.md) | 卡牌数值：平衡的验收标准、建模方法、装备衍生 |
| [design/balance-notes.md](design/balance-notes.md) | 调数值的经验：怎么读数据、时机、体系和辅助卡、强卡和克制、调整的方法 |
| [design/levels.md](design/levels.md) | 现有关卡的数据与解（两关都待重做） |
| [design/card-workbook.xlsx](design/card-workbook.xlsx) | 卡牌设计表：角色、装备（`just workbook` 从正式数据生成，备注和新设计手写）、觉醒（`just awaken` 生成）、出场率、词条；正式数据以 `data/cards.json` 为准 |
| [design/talent-workbook.xlsx](design/talent-workbook.xlsx) | 天赋的实装表，`just talents` 从 `data/talents.json` 生成 |

## 界面

| 文档 | 内容 |
|---|---|
| [design/art-direction.md](design/art-direction.md) | 美术：画风、控件的样式、卡面、紧凑模式、素材的生成 |
| [design/ui.md](design/ui.md) | 界面和交互：原则、尺寸和安全区、查看一张卡、菜单和返回、摆阵、各页面 |

样稿在仓库外的 `../design-workspace/`。

## 数据和工具

| 文档 | 内容 |
|---|---|
| [data/README.md](../data/README.md) | 数据文件的字段 |
| [engine/README.md](../engine/README.md) | Rust 版结算：结构、命令、怎么对照 GDScript 版读 |
| [tools/README.md](../tools/README.md) | Python 工具：模拟、数值试验、经济估算、觉醒、设计表、美术素材 |
| [tests/README.md](../tests/README.md) | 测试：命令、每个测试文件覆盖什么、用例、截图 |

## 进度和计划

| 文档 | 内容 |
|---|---|
| [roadmap.md](roadmap.md) | 路线图：接下来的安排、各阶段的细节、功能待办 |
| [../PROCESS.md](../PROCESS.md) | 进度：做完的（每一件的计划和 issue）、进行中、留着的问题 |
| [plans/](plans/) | 进行中和没做的计划，每个阶段开工前写一份，用户确认后开 issue。现在有：[plans/opponent-model.md](plans/opponent-model.md)（对手和奖励的模型：模拟的方法和结论）、[plans/opponent-model-dev.md](plans/opponent-model-dev.md)（把结论做进游戏的开发计划，已做完，调过一轮后归档）、[plans/diamonds-skins.md](plans/diamonds-skins.md)（钻石、皮肤、教学关、首次打开的对话框；教学关的设计已归档：[plans/archive/tutorial-levels.md](plans/archive/tutorial-levels.md)） |

## 存档（不再更新）

| 文档 | 内容 |
|---|---|
| [plans/archive/](plans/archive/) | 做完的计划和执行记录（35 份），每份对应哪个阶段见 `PROCESS.md` 的表 |
| [design/balance-report-*](design/) | 数值校正的模拟报告；`2026-11-22` 是收尾版的全阶段结果（`.html` 是趋势图） |
| [design/lobby-report-2026-11-29.md](design/lobby-report-2026-11-29.md) | 整局模拟定版那一轮的报告 |
| [design/economy-report-2026-11-29.md](design/economy-report-2026-11-29.md) | 经济系统的估算：均衡阵容的价格和成型回合（`.html` 是图表；`2026-11-25` 是定商店格子数和升级经验时的那一版） |
| [design/gold-report-2026-11-26.html](design/gold-report-2026-11-26.html) | 按金币约束搜索的结果：各回合档每张卡普通、觉醒的出场率 |
| [takeover/](takeover/README.md) | 接手调查：Godot 现状、旧 Python 脚本、桌游资料、素材库 |
