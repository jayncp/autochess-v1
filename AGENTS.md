# AGENTS.md

牛马自走棋（autochess-v1）：Godot 4.7.2 卡牌自走棋，单机为主，计划加局域网对战，移动端优先、兼顾 PC。
与用户用中文交流，卡牌用中文名沟通。

## 现状

- 阶段：阶段 3（卡牌补全）第一轮完成：1★/2★ 共 27 张角色、19 件装备，记录见 `docs/plans/stage-3-cards.md`。UI 重做已完成（计划 `docs/plans/ui-redesign.md`，规范 `docs/design/art-direction.md`，设计稿在仓库外的 `../design-workspace/`）；战斗特效和回放节奏已完成（计划和执行记录 `docs/plans/effects-pacing.md`，样稿和节奏原型也在 `../design-workspace/`）；设置和存档已完成（计划 `docs/plans/settings-save.md`，存档格式 `docs/design/save-data.md`）；阶段 3 第二轮（3★/4★/5★）已完成：设计记录 `docs/plans/stage-3-high-stars.md`，开发记录 `docs/plans/stage-3-high-stars-dev.md`，现在共 87 张角色、57 件装备。Rust 版结算已完成（计划和执行记录 `docs/plans/rust-engine.md`，PR #31–#33）；数值校正已做完一轮（记录 `docs/plans/balance-tuning.md`，经验 `docs/design/balance-notes.md`），校正的结果已经写进正式版（新机制、数据、回放表现，计划和执行记录 `docs/plans/balance-port.md`，issue #36）；两个关卡因此待重做（`docs/design/levels.md`）；平衡指标只用阶段搜索，有效战力的工具和目标已去掉（issue #39）；阵容码（一方阵容写成一段文字，科研模式里导出、导入）已完成，规范 `docs/design/lineup-code.md`（issue #44）；经济系统已有初步的设计和估算（经济表 `docs/design/economic-system.xlsx`，说明 `docs/design/economy.md`，issue #46）；按金币约束的阵容搜索和卡牌觉醒的第一轮测试已完成（记录 `docs/plans/gold-search.md`，觉醒的规则 `docs/design/awakening.md`，issue #48）；实战测试（整局模拟）做完了，卡牌数据定版（记录 `docs/plans/route-sim.md`，定版那一轮的报告 `docs/design/lobby-report-2026-11-29.md`，issue #50）：财富改成了带时机的特殊技能，军团圣盾改成"受到的非战斗伤害减半"，鹦鹉、圣狮、精灵祭司的觉醒方案和几张牌的数值改了；模拟只用来找明显的毛病，留下的（5★ 装备集中、一批没人用的牌、存钱走不通）给真人试玩和天赋系统；冒险模式的规则有了讨论稿（`docs/plans/adventure-mode.md`）；带商店的构筑页面有了样稿和交互规则（`docs/plans/shop-build-ui.md`）；统一各模式的查看、点击和摆阵（计划 `docs/plans/interaction-unify.md`）已完成：1a 是查看和菜单（快看、细看面板、未知的牌、右上角的齿轮菜单、盖着的设置、紧凑模式进菜单，issue #52），1b 是摆阵（拖动层的区域和动作名、双击上场、科研模式去掉选中卡位、手牌的排法、手机的安全区和点击范围，issue #54）；觉醒进游戏已完成（计划和执行记录 `docs/plans/awakening-in-game.md`，issue #56）：两种结算都认两次 / 两轮 / 两份和下四位、对方前四位，觉醒牌在 `data/awakened.json`（`just awaken` 生成），卡面是流金的蒙版加金色卡名 `*`，科研模式、图鉴、阵容码、细看面板、快看都认得；卡牌相关的 Excel 表已整理到这一版（记录 `docs/plans/workbook-sync.md`）；对局状态的纯逻辑已完成（计划和执行记录 `docs/plans/run-state.md`，issue #58）：`RunState` 管一局里备战那一半（金币、经验、等级、商店、手牌、队列、买卖升级、摆阵、三张合成、存和读），牌库 `CardPool` 和统一的抽取，经济规则从经济表导出到 `data/economy.json`，`just run-demo` 在终端里走几个回合；商店构筑页面已完成（计划和执行记录 `docs/plans/shop-build-dev.md`，issue #60）：主菜单进"冒险（试玩）"就是带商店的备战页面，按正式的经济规则买卖、刷新、锁定、升级、摆阵、三张合成，开战打一个临时对手（机器人运营的另一个 `RunState`），打完进下一回合；还有合成的动画、商店收起的细栏、概率表、PC 快捷键和按住 Tab 的提示；144 张卡都有了新画风的卡图（基础版，只画形象、没有特效；计划和每张的设计 `docs/plans/card-art.md`，原图、提示词、脚本在仓库外的 `../design-workspace/cards/`）；之后是冒险模式的设计（对手库、卡包、生命、存档点）。卡牌设计表在 `docs/design/card-workbook.xlsx`（角色、装备、出场率三页由 `just workbook` 生成，觉醒页由 `just awaken` 生成，说明、词条手写）。仓库 `main`，远程 `jayncp/autochess-v1`（公开）。进度见 `PROCESS.md`，路线图见 `docs/roadmap.md`。
- 可用：科研模式（自由摆阵对战，可以用觉醒牌，阵容码导出、导入）、闯关（2 个解谜关，记录通关；数值校正后待重做）、图鉴（可以切到觉醒版）、战斗演出（速度/跳过）、设置。冒险（试玩）：带商店的备战页面和临时对手，没有对手库、卡包、生命、存档。线下对战未实现。
- 战斗结算在纯逻辑模块 `scripts/core/battle_sim.gd`（`BattleSim`），输出结果和事件日志；装备合并和各种显示顺序在 `CardDB`。战斗场景 `scenes/battle/battle_manager.gd` 只按事件日志回放动画。Rust 版结算在 `engine/`，只算结果、供批量模拟（命令行和 Python 绑定，`tools/` 默认用它），GDScript 版是规则的基准实现。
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
- 羁绊和升星暂不做。

## 目录

- `data/`：`cards.json`（一卡一行）、觉醒牌 `awakened.json`（`just awaken` 按各卡的方案 `awaken-templates.json` 生成，不要手改）、经济规则 `economy.json`（`just economy export` 从经济表导出，不要手改）、`levels.json`，字段见 `data/README.md`
- `i18n/`：翻译表 `data.csv`（`card.<id>`、`race.<id>`、`timing.<id>`、`timing_desc.<id>`（时机说明）、`keyword.<id>`、`keyword_desc.<id>`（词条说明）、`effect.<id>`（描述型特殊技能的整句）、`level.<id>`）、`ui.csv`（`ui.<场景>.<名称>`）
- `scenes/`：场景和脚本放在一起
  - `app/`：启动场景
  - `menu/`、`sandbox/`（科研模式）、`level/`（关卡选择和布阵）、`adventure/`（冒险（试玩）的备战页面：页面 `build`、卡牌和拖放 `BuildBoard`、经济区 `EconPanel`、商店牌的标注 `ShopOffer`、收起后的简写 `ShopMini`、合成的动画 `MergeFx`、概率表 `OddsTable`、按住 Tab 的快捷键 `KeyHints`）、`battle/`（战斗界面；`battle/fx/` 是战斗特效：飘字 `FloatBadge` 和飘字层 `BadgeLayer`，特效 `FxEffect` 和特效层 `FxLayer`，阵亡烧散的着色器）、`book/`（图鉴）、`settings/`（设置）
  - `components/`：卡牌、卡位（`CardSlot`）等共用组件；`components/card/`：卡牌根节点 `card.tscn` 管拖放和悬停，卡面由 `CardFace`（`card_face.gd`，含未知的牌、觉醒牌的流金蒙版）画，`load_card.gd` 按 id 生成卡牌、给出卡面文字和觉醒后变了什么，`UnitPortrait` 是关卡详情里的圆形头像，快看 `CardPeek`，细看面板 `CardDetail`；`components/board/` 是布阵界面共用的布局、拖放（`BoardDrag`）和拖动层（`DragLayer`：跟手的小卡、大图、能放的区域和动作名）、阵营旗帜；`components/ui/` 是界面控件（`UiButton`、只有图标的 `HitButton`、`MenuItem`、盖在页面上的一层 `Modal`、`Dialog`、齿轮菜单 `GameMenu`、`FilterOption`、`TabButton`、"我方 / 对方"的切换 `SideToggle`、阵容码面板 `LineupCodePanel`、手机的安全区 `SafeArea`、金币 `Coin`、金色标题着色器）
- `scripts/`：`core/`（`CardDB`、`LevelDB`、`BattleSim`；阵容码的读写 `LineupCode`；设置 `GameSettings`、进度存档 `SaveData`；对局状态 `RunState`、对局设定 `RunConfig`、牌库和抽取 `CardPool`、自动运营的机器人 `RunBot`、冒险（试玩）的一局 `TrialRun`）、`global_var.gd`（场景之间共享的静态变量：开战的阵容和来自哪个关卡、是不是手机）
- `cli/`：GDScript 无头命令，如 `sim.gd`（批量模拟）、`build_theme.gd`（生成主题）、`run_demo.gd`（对局状态的演示）
- `assets/`：`cards/<id>.png`（卡图，透明底 512×512，由仓库外的 `../design-workspace/cards/` 生成，不要手改；以后新加的卡没有卡图时，卡面上显示淡显的种族图标）、`backgrounds/`、`ui/`（主题 `theme.tres`、图标、卡牌边框和法阵、控件贴图、飘字的饰板 `ui/fx/`，都由脚本生成）、`fonts/`（子集化的字体和字体变体）
- `tests/`：测试（入口 `run_tests.gd`，对局状态的在 `run_state_tests.gd`，冒险（试玩）备战页面的冒烟检查在 `shop_page_tests.gd`）。规则用例和测试卡在 `tests/cases/`（规则用例只用测试卡，Rust 版共用；阵容码的用例用正式卡），说明见 `tests/README.md`
- `engine/`：Rust 版结算（Cargo 工作区，带 `.gdignore`），和 GDScript 版逐函数对应、逐场一致，说明见 `engine/README.md`
- `tools/`：Python 分析和平衡实验、美术素材生成（uv 管理，带 `.gdignore`；批量模拟通过 Rust 版的 Python 绑定，第一次运行时自动编译），说明见 `tools/README.md`；数值试验（分阶段的阵容搜索）在 `tools/autochess_tools/balance/`，数据在 `tools/balance/`；经济系统的估算在 `tools/autochess_tools/economy/`；卡牌觉醒的生成在 `tools/autochess_tools/awaken.py`（觉醒牌只在这里生成）

## 命令

- 运行：`just run`，在电脑上按手机的样子运行：`just run-phone [窗口大小]`（手机比例的窗口、按手机操作、模拟安全区）；对局状态的演示：`just run-demo [种子] [回合数]`（按一套简单的打法自动走几个回合，打印每一步发生了什么和之后的金币、等级、商店、手牌、队列）；测试：`just test`（Godot 的测试约 2 秒，最后跑 Rust 版的测试；说明和维护方法见 `tests/README.md`）
- Rust 版：`just rs-test`（测试，含共用用例）、`just rs-check`（`cargo fmt --check` 和 `cargo clippy`，含 Python 绑定，警告当错误）
- 批量模拟：`just sim <输入.jsonl> <输出.jsonl> [--cards <额外卡牌.json>] [--trace] [--threads N]`（Rust 版，单线程约 57 万场/秒，默认用全部核心）；`just sim-godot`（Godot 版 `cli/sim.gd`，格式相同，单进程约 4300 场/秒，`--log` 带事件日志）
- 对拍和测速：`just diff-sim [场数] [--cards 额外卡牌.json]`（同一批随机对局分别用 Godot 和 Rust 跑，逐场比较，默认 100 万场）、`just bench`；`just rs-build` 构建 Rust 版的命令行并更新 Python 绑定（上面几条会自动先做）
- 关卡检查：`just level-check [关卡文件.json]`；回放时长：`just replay-time [场数] [--stars 1,2] [--awakened]`（1 倍速，随机对局的平均、P90、各段落和最长的时点；`--awakened` 角色都换成觉醒版，阵容一一对应）；平衡实验：`just experiment <名字>`；数值试验：`just balance <模块> [参数]`（`run` 六个阶段的阵容搜索、`check` 复核一张卡、`compare` 比较报告、`sheet` 读写试验表，流程见 `tools/README.md`）；经济系统：`just economy <模块> [参数]`（`export` 把游戏要用的数写成 `data/economy.json`，改了经济表要重跑，测试会核对；`price` 给均衡阵容算期望花费和凑齐的回合，`report` 做成一页图表，读 `docs/design/economic-system.xlsx`）；卡牌觉醒：`just awaken`（按方案写觉醒牌 `data/awakened.json` 和设计表的"觉醒"页），按金币约束的搜索是 `just balance gold run/report <回合>`，整局模拟是 `just balance lobby run/report/check`（演化、出报告、定点检查一处数据改动，用法见 `tools/README.md`）；卡牌设计表：`just workbook`（改了卡牌数据、卡名、卡图之后重跑，测试会核对）；Python 检查：`just tools-check`
- 美术素材：`just fonts`（字体子集）、`just art`（图标、卡框、法阵、控件贴图、飘字饰板，之后重建主题）、`just theme`（只重建主题）；截图：`just shots <目录> [宽度] [高度] [nosafe]`（需要窗口；画在固定大小的视口里，手机宽度 2376 也是原尺寸，按样稿模拟手机的安全区，给 `nosafe` 不模拟）。规范见 `docs/design/art-direction.md`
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
- 存档在 `user://`（目录 `niuma_autochess`），文件和字段见 `docs/design/save-data.md`；改存档格式时按那里的规则升版本。测试和截图用各自的文件名，不读写玩家的存档。
- 协议暂定：代码 AGPL-3.0-or-later，美术/数据/文档 CC BY-SA 4.0。
- 开发流程：阶段性任务先在 `docs/plans/` 写计划，用户确认后开 issue，在分支上开发，通过 PR 合并；小修改直接提交到 main。
- 每次开 PR 之前检查文档：`AGENTS.md`、`PROCESS.md` 和 `docs/` 下的活文档，删掉过时内容，同步代码改动，更新进度。
- 活文档和决策记录只保留现行内容：改了就直接改写，不保留新旧对照，以前的版本查 git 历史。已完成的阶段计划、`docs/takeover/`、`balance-report-*` 是存档，不改。
- 阶段 PR 开之前先给用户审（推分支、汇报改动和验证方法），审过再开 PR。
- 小修改（文档、计划等）可以直接提交并推送到 main，不必逐次确认；阶段任务的 PR 合并、破坏性操作之前，先征得用户同意。
- commit 信息用中文简述，不加 AI 署名。
- 改战斗规则：先改 GDScript 版，`just record` 重录用例并逐条核对；规则或事件格式变了 `BattleSim.VERSION` 加一；再照着改 Rust 版的同名函数和 `VERSION`，`just rs-test` 通过，`just diff-sim` 零差异（见 `engine/README.md`）。
- 结构、约定或决策变化时，同步更新本文件。
