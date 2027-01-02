# AGENTS.md

魔法队列（autochess-v1）：Godot 4.7.2 卡牌自走棋，单机为主，另有多人对战（局域网和线上联机），移动端优先、兼顾 PC。
与用户用中文交流，卡牌用中文名沟通。

## 现状

- **做到哪了**：版本 0.4.0-alpha，路线图的阶段一、二做完了（卡牌和卡图、两版战斗结算、冒险模式、对局记录、局外的内容），按 0.3.0 的对局记录调过一轮（0.3.1：战斗的几处规则和数值、冒险的奖励和结算、对手曲线）；0.3.2：冒险收起商店后显示对手、战斗结束后的回放、音效和音乐；阶段三的多人做完了（0.4.0，还没发：等用户整体试过）：局域网联机，和经过中转服务 game-bridge 的线上联机，规则和做法 `docs/design/versus.md`，两种都在真机上试过；0.4.0 另调了一轮卡牌（金甲虎王、虎尾神鞭、全知法袍、大王花、神裁者、九尾灵狐、丛林神庙，经验 `docs/design/balance-notes.md`）；天赋往后排（阶段四），用户接着收集对局记录。每一件做了什么、对应的计划和 issue 见 `PROCESS.md`，接下来的安排见 `docs/roadmap.md`，文档的索引见 `docs/README.md`；仓库 `main`，远程 `jayncp/autochess-v1`（公开）。
- **可用**（规则见各份设计文档，界面和交互见 `docs/design/ui.md`）：
  - 主菜单六项：单人模式（选择框里是冒险、闯关、对局记录）、多人模式（弹出多人的入口）、科研模式、图鉴、设置、退出游戏（先确认）。启动后进主菜单弹一次首次打开的对话框（告诉新玩家先去哪；"关闭"下次还弹，"不再弹出"记进设置；文字是占位的）。主菜单右上角是更新公告（每个版本改了什么，`data/update_notes.json`；有没看过的新版本时按钮带红点，不自动弹出；设置页最下面的版本号也能打开）。
  - 科研模式：自由摆双方阵容对战，可以用觉醒牌，阵容码导出、导入。
  - 闯关：教学关、解谜关两个标签页（`docs/design/levels.md`）。教学关十关，按顺序解锁（开发模式下都能打），进关弹开场的框（文字加一栏同细看面板的说明，布阵页上可以再看），第一次通关给 1 钻石，十关都通关送皮肤；开场的文字每关先讲新内容、再是一段提示。打完的按钮：输了、平了是再试一次、关卡选择，赢了是下一关、关卡选择。解谜关还没有（原来的两关拿掉了，以后重做）。
  - 冒险：开局选难度（简单、中等、困难，后两档通关上一档解锁；生命、每回合能重打几次、对手的信息和强度按难度），从第 1 回合打到通关或出局的一局（每回合一个卡包，弱对手输赢都给、强对手赢了才给、另给金币，没赢扣 1 点生命、给 7 金币；最后一个回合只有首领，没赢可以再战；`docs/design/adventure.md`），保存并退出、继续或新的一局；每一局自动存对局记录，每一档的战绩记进进度存档；一局结束时按进度、强对手、通关给钻石（局外货币，结算页上列出来），加进进度存档；第一次通关一档难度送一张皮肤（结算页上弹提示）。
  - 对局记录：列表（留着、删除）、一局的页面（每回合的对手、阵容、结果，看战斗、分享，"从这里开始""接着打"：接出来的一局不给局外的奖励；点对手的牌子、"我方"复制这一方的阵容码）；`just run-record` 打印和重演，`just run-build` 按脚本构造一局。
  - 图鉴（可以切到觉醒版；卡牌 / 皮肤两个分区，顶栏是钻石的数，细看里切皮肤、用钻石买、换上）、战斗演出（速度、跳过，打完可以回放这一场）、设置（"下场时拆开装备"；"收起商店后显示"：备战页收起商店后是完整对手（默认，没有细栏）、商店和对手，还是更大的牌；"新手指引"再看首次打开的对话框；"声音"：音乐、音效的音量和静音；最下面是游戏的版本）。
  - 声音：平时、战斗两首音乐，界面、备战、战斗的音效（`docs/design/ui.md` 第 7 节）；播放只走 `Audio`，页面不直接碰播放器，什么事放什么在 `SoundRules`。
  - 皮肤：卡牌的异画，五档品质，第一批 11 张（`data/skins.json`，规则 `docs/design/adventure.md` 第 11.2 节）；`SkinDB` 管数据和解锁（买、第一次通关一档难度送、教学关都通关送、启动时补发），取卡图只走 `CardArt`（按用着的皮肤）。
  - 齿轮菜单：继续、阵容码（闯关布阵、冒险的备战页面，只能导出）、设置（紧凑模式、收起商店后显示什么在设置里）、退出。
  - 开发模式（设置里，默认关）：冒险的备战页面收起商店下面的"调试"（调试控制台），图鉴里改钻石和皮肤，教学关、难度都能选。
  - 多人模式（规则 `docs/design/versus.md`，界面 `docs/design/ui.md` 6.12）：同一个网里的设备联机打完一局，人不够用人机补：加入房间（找到的列出来，或者填地址）、断了自己重连、线上联机（经过中转服务 game-bridge：线上服务的设置、房间码、复制和粘贴加入信息）、名片、准备房间、备战页、拍卖、战斗（切换看谁）、出局、观战（申请接管）、名次表、回到房间再来一局、房间管理、继续上次的房间、对局记录（只有房主那边有：列表、名次表、分享）。
- **战斗结算**：纯逻辑模块 `scripts/core/battle_sim.gd`（`BattleSim`），输出结果和事件日志；装备合并和各种显示顺序在 `CardDB`，加成的标签怎么作用到卡上在 `CardTags`。战斗场景 `scenes/battle/battle_manager.gd` 只按事件日志回放动画；多人的战斗给它选项 `versus: {clock}`（`clock` 返回战斗阶段的第几秒），放几倍速、演到哪都由这只钟定，差得多了就定位过去，阶段的秒数和回放的秒数的换算、倍速和封顶在 `VersusClock`，都演完之后的倒数也在它那里，一场多久、每个时点从第几秒开始由 `BattleLength` 只按事件日志算（做法见 `docs/design/versus.md` 3.4）；切到另一场是 `show_fight`。流程里的等待只走 `wait`、`_after`，不直接等计时器，不然多人的时长和定位就不对；改了主流程里的等待，`BattleLength` 跟着改（测试逐场核对）。GDScript 版是规则的基准实现；Rust 版在 `engine/`，只算结果、供批量模拟（命令行和 Python 绑定，`tools/` 默认用它），不认标签。
- **对局状态**（冒险模式，`scripts/core/`；页面只调它们的操作、问它们的数）：
  - `RunState`：一局里备战那一半：金币、经验、等级、商店、手牌、队列、买卖升级摆阵（含插到两张牌中间，谁挪到哪的 `insert_plan` 闯关、科研模式也用）、三张合成、效果牌、待选的天赋和牌、待处理的事件、生命、天赋的状态、调试的操作 `debug_*`。一张牌是一项 `{card, tags, equip}`，搬动时整项搬。
  - `RunStateCodec`：`RunState` 的存和读；`RunConfig`：对局设定；`CardPool`：牌库和统一的抽取。
  - `ItemDB`：效果牌；`TalentDB`：天赋的定义；`EventDB`：特殊事件的定义（随回合变的数写成 `by_turn`）。
  - `TalentEngine`：天赋自己的那一层（什么时候触发、计数、拿到时、一直生效的）；`RunEffects`：天赋、事件、效果牌共用的"做什么"（上下文 `RunEffects.Context`）；`TeamBonus`：全队的加成，按场上的阵容现算。
  - `AdventureRun`：冒险的一局（对手和对手的看法、精英和首领（对手是哪一种只问 `foe_kind`）、天赋和事件的回合、开战、结算（这个对手、这个结果给什么只问 `payout`）、存档点、重来（每回合的次数按难度）、最后一个回合的再战（读回存档点之后补状态都在 `_reload`）、调试的赢输和代打、从记录接着打、记战绩、挣钻石）；`RunSave`：它的存档 `run.json`。
  - `RunRecord`：对局记录（边打边记、重演和核对，只读当前格式；重打了几次从操作里数 `redos`），接在 `RunState`、`AdventureRun` 的回调 `on_op` 上；文件的规矩（起名、清理、留着、压缩读写）在 `RecordFiles`，和多人的记录共用；`RunBuild`：构造对局；`RunBot`：机器人（打一个回合、代打；备战可以一步一步做 `begin`、`next`，冒险一口气做完 `build`；多人拍卖的出价 `pick_bid`）。
  - 多人（规则和做法 `docs/design/versus.md`）：`VersusRun`，和 `AdventureRun` 并列的一局：座位（每个一份 `RunState`，牌库指着同一个）、阶段和截止时间（时间由外面喂 `advance`）、结算、出局和名次、存和读。座位的操作只走 `act(座位, 操作, 参数)`，能做的列在 `OPS`；人机也走它，按 `versus.json` 的间隔一步一步做（随机但由种子定）；换人、掉线、暂停是另外几个函数，谁能做由外面管。座位的总金币（`Seat.earned`）接在 `RunState.on_gold` 上：金币每次变多都算，拿回自己的钱（卖牌、取回存进天赋的本金）走 `RunState.take_back` 就不算，新加给金币的来源不用管它；`VersusPairing` 配对，`VersusAuction` 拍卖的出价，`VersusView` 某个人能看到什么（别人的公开信息、冻结、观战只在这里定），`VersusSave` 存档 `versus.json`；`VersusRecord` 房主那边的对局记录（接在 `on_op`、`on_point` 上；重演照记录里的步子做，人机也是；文件里不能有真人的编号；改了结构 `VersusRecord.FORMAT` 加一）。
  - 多人的消息（消息的表和做法在 `docs/design/versus.md` 3.2、3.3）：`VersusLink` 连接的接口（上面两层只认它；编成字节后超过 1 KB 的用 zstd 压，收的时候认得出来，测试里看字节要用 `VersusLink.unpack`），`VersusMemoryHub` 内存里的实现，`VersusWsHost`、`VersusWsClient` 是 WebSocket 的（一条连接 `VersusSocket`）；线上的（`docs/design/versus.md` 3.7，协议在 `../game-bridge/docs/protocol.md`）是 `VersusRelayHost`、`VersusRelayClient`（一条连接 `VersusRelaySocket`，测试换成假中转 `tests/fake_relay.gd`；常量、错误、加入信息的写法 `VersusRelay`）；房主那头把内存里的和网络上的并成一个在 `VersusHostLink`；局域网里找房间：`VersusBeacon` 广播、`VersusFinder` 收、`VersusLan` 是内容和地址的编解；`VersusHost` 房主：房间（座位、观战位、密码、准备、谁能做什么）、把请求转给 `VersusRun.act`、把每个人的 `view_for` 里变了的发出去、读存档重开；`VersusClient` 客户端：手里的状态 `view()`、预演 `act`（碰没碰占位的牌库和随机数由它自己看）、房间的操作 `ask`、阶段的钟 `seconds()`；`VersusWire` 两边共用的协议版本、校验值、变化的写法。改了消息、压缩的写法就给 `VersusWire.PROTOCOL` 加一（现在是 6）；发给别人的东西里不能有真人的编号。
  - 多人的页面（`scenes/versus/`）只认 `VersusClient`：`VersusSession` 常驻、每帧喂钟和收发（自己当房主：房主和自己的客户端在一个进程里；加入别人的：断了自己重连；线上的房主和中转服务断了也自己连回去；测试把 `online` 关掉不占端口），`VersusFlow` 按客户端手里的状态定该在哪一页；战斗里看哪一场由 `VersusBattle` 管。`VersusClient.state` 随时会换成新的对象，页面不能拿着旧的；`changed` 只记下"变了"，一帧画一次。
  - `GameVersion`：游戏的版本号和数据的指纹（多人的另一个，多算两个文件）；`JsonIO`：JSON 读写的小工具。
  - 经济规则的数在经济表 `docs/design/economic-system.xlsx`，导出到 `data/economy.json` 和多人的 `data/versus_economy.json`（说明 `docs/design/economy.md`）。
- **觉醒**：三张相同的角色合成一张觉醒牌，规则 `docs/design/awakening.md`；觉醒牌在 `data/awakened.json`（`just awaken` 生成）。
- **平衡**：数值按对局阶段搜索均衡阵容来校正，整局模拟只用来找明显的毛病；留下的（5★ 装备集中、一批没人用的牌、存钱走不通）给真人试玩和天赋系统。方法和经验见 `docs/design/card-design.md`、`docs/design/balance-notes.md`，工具见 `tools/README.md`。
- **卡牌设计表**：`docs/design/card-workbook.xlsx`（角色、装备、出场率三页由 `just workbook` 生成，觉醒页由 `just awaken` 生成，说明、词条手写）。天赋的实装表 `docs/design/talent-workbook.xlsx`（`just talents` 从 `data/talents.json` 生成）；天赋的草稿和审核意见在用户桌面的天赋设计表里（仓库外，只读）。
- **界面和美术**：美术规范 `docs/design/art-direction.md`，界面和交互 `docs/design/ui.md`。样稿、卡图的原图和脚本在仓库外的 `../design-workspace/`（先读它的 `README.md`）。

## 核心规则（规则以设计文档为准，来由看决策记录 `docs/decisions.md`）

- 卡牌数值以 `data/cards.json` 为准，中文名以 `i18n/data.csv` 为准；旧表格只作参考。
- 核心理念"大毒盾"：大克盾、盾克毒、毒克大。致命+庇护叠加是天花板级机制。
- 战斗是确定性的：只有交战位互相攻击。
- 一个时间节点从上到下：特殊技能（记 → 增 → 删 → 改 → 加 → 减 → 醒 → 财）→ 被唤醒的一组 → 原本的一组；每组按 狂暴 → 集结 → 支援 → 振奋 → 腐蚀 → 湮灭 分拍（作用对象由近及远，先加后减），双方同一拍同时生效。时点中途不判死。
- 伤害流程：庇护（带层数，每次消耗一层）→ 坚固 → 减半（带减半效果的角色）→ 扣战斗力。致命没被庇护挡下就直接击杀（坚固、伤害减半挡不住；对方免疫致命时按普通对撞算）。
- 平局：连续 20 次交战无人阵亡。
- 格子模型：装备像一张卡盖在角色卡上，时机、基础技能各两格，特殊技能一格；逐格覆盖（数据里用 `"clear"` 表示清空），再把两格合并。通常角色填 1、装备填 2，就是叠加。战斗力不分格，直接相加。
- 术语见 `docs/design/battle-rules.md` 第 1 节，卡面写法、显示顺序、分隔符见第 7 节：用"基础技能"不用"普通技能"，卡面不说"在场"。
- 平衡：角色和装备各自平衡；数值按对局阶段搜索均衡阵容来校正（验收：没有废卡、没有一家独大）。不给各星级定强度目标，警戒线见 `docs/design/card-design.md` 第 1 节。
- 羁绊暂不做；升星只有"三张相同的角色合成觉醒牌"这一种（`docs/design/awakening.md`）。

## 目录

- `data/`：`cards.json`（一卡一行）、衍生卡 `derived.json`（成长装备，不进牌库、图鉴不列）、特殊事件 `events.json`、觉醒牌 `awakened.json`（`just awaken` 按各卡的方案 `awaken-templates.json` 生成，不要手改）、经济规则 `economy.json`（`just economy export` 从经济表导出，不要手改）、多人的规则 `versus_economy.json`（同上导出，不要手改）和 `versus.json`（手写：时间、配对、人机的间隔和头像）、闯关的关卡 `levels.json`（组、卡位、第一次通关的钻石、开场的框里列的说明）、冒险模式的回合表 `adventure.json`、对手库 `opponents.json`（`just balance trial export` 生成，不要手改）、效果牌 `items.json`、天赋 `talents.json`（改了要跑 `just talents`）、皮肤 `skins.json`、更新公告 `update_notes.json`（每条正文直接写中文，不走翻译表），字段见 `data/README.md`
- `i18n/`：翻译表 `data.csv`（卡牌 `card.<id>`、`race.<id>`、`timing.<id>`、`timing_desc.<id>`（时机说明）、`keyword.<id>`、`keyword_desc.<id>`（词条说明）、`effect.<id>`（描述型特殊技能的整句）和它用的 `scope.`、`target.`、`times.`、`count.`（前后几位的"一""两""三"）；关卡 `level.<id>`、开场的文字 `level_intro.<id>`；效果牌 `item.<id>`、`item_desc.<id>`；天赋 `talent_desc.<id>`、`talent_category.<类别>`；加成的标签 `tag.<种类>`；事件 `event.<id>`、`event_desc.<id>`、`event_option.<事件>.<选项>`，事件卡上列的短名字 `event_option_short.<事件>.<选项>`（可以没有）；多人的人机的名字 `bot.<id>`；皮肤的系列 `skin.<系列>`、品质 `skin_quality.<品质>`、解锁的条件 `skin_unlock.<种类>`）、`ui.csv`（`ui.<场景>.<名称>`）
- `scenes/`：场景和脚本放在一起
  - `app/`：启动场景
  - `menu/`（主菜单，单人模式的选择框 `SoloSelect`：冒险的三种情况、闯关、对局记录；选难度的一层 `DifficultySelect`；首次打开的对话框 `WelcomeDialog`；更新公告的面板 `UpdateNotesPanel`）、`records/`（对局记录的列表 `RecordList`、一局的页面 `RecordPage`、分享文件 `RecordShare`）、`sandbox/`（科研模式）、`level/`（关卡选择 `level_select`、关卡的一格 `LevelTile`（已通关、没解锁的样子）、布阵 `level_setup`、开场的框 `LevelIntro`）、`adventure/`（冒险模式：备战页面 `build`（`AdventureBuild`；和多人共用的一半是 `BuildPage`：布局、商店、拖放、待选的牌、快捷键；操作走 `act`，做完之后的事写在 `then` 里）、卡牌和拖放 `BuildBoard`、商店的底板和收起后的细栏 `ShopFrame`（完整对手时细栏也没有：`bare`）、经济区 `EconPanel`、商店牌和待选的牌的标注 `ShopOffer`、收起后的简写 `ShopMini`、完整对手时只读的金币和等级 `EconTag`、合成的动画 `MergeFx`、概率表 `OddsTable`、按住 Tab 的快捷键 `KeyHints`；左下角的牌子 `RunPlaque`、回合和生命的样子 `RunLook`（牌子、概况、结算页、选择框、对局记录共用）、战斗区那一列 `BattleColumn`、对手那一行 `FoeRow`（整行能点）、收起商店后的对方一排 `FoeStrip`、强弱的牌子 `TierBadge`、选对手的一层 `PickLayer`、占商店位置的待选 `PendingPanel`（只放待选的牌）、可以收起的弹窗 `FoldLayer`：选天赋的 `TalentLayer`、特殊事件的 `EventLayer`（两个弹窗的流程 `TalentEventFlow`），事件卡 `EventCard`、调试控制台 `DebugConsole`、它的选的面板 `ItemChooser`（带筛选和搜索框）、打开卡包的动画 `PackFx`、回合进度 `RoundTrack`、这一局的概况 `RunStatus`（框和天赋在和多人共用的 `StatusPanel`）、结算页 `RunSummary`）、`battle/`（战斗界面，结束时的按钮由开战的一方给（`options`）；回放多久 `BattleLength`；`battle/fx/` 是战斗特效：飘字 `FloatBadge` 和飘字层 `BadgeLayer`，特效 `FxEffect` 和特效层 `FxLayer`，烧散的着色器和 `Dissolve`（阵亡的卡、删掉的天赋卡））、`versus/`（多人：连接 `VersusSession`、换页面 `VersusFlow`；入口 `VersusLobby`、名片 `PlayerCard`、`CreateRoom`、`JoinRoom`、线上服务的面板 `OnlineService`、等线上的房间建好 `RelayWait`、`PasswordDialog`、准备房间 `VersusRoom`、备战页 `VersusBuild`（右下一列 `VersusColumn`、对手 `VersusFoe`、倒计时 `VersusTimer`、牌子 `VersusPlaque`、点它打开的这一局的概况 `VersusStatus`（回合进度 `VersusTrack`）、对方一排 `VersusStrip`、在等的圈 `WaitMark`）、右上角齿轮下面常驻的玩家的一列 `VersusRail`（备战页、战斗页共用）、拍卖 `AuctionLayer`、战斗页上双方是谁和这一轮的几场 `VersusBattle`、出局的框 `VersusOut`、玩家列表 `PlayerList` 和细看 `PlayerDetail`、房间管理 `HostPanel`、连接的提示 `NetHint`、名次表 `VersusResult`、对局记录的列表 `VersusRecordList`；开发模式里量开战、切换的耗时 `VersusProbe`；头像 `VersusFace`、共用的小部件 `VersusLook`）、`book/`（图鉴：卡牌、皮肤两个分区）、`settings/`（设置）
  - `components/`：卡牌、卡位（`CardSlot`）等共用组件；`components/card/`：卡牌根节点 `card.tscn` 管拖放和悬停，卡面由 `CardFace`（`card_face.gd`，含未知的牌、觉醒牌的流金蒙版）画，`load_card.gd` 按 id 生成卡牌、给出卡面文字和觉醒后变了什么，`UnitPortrait` 是圆形头像（关卡详情的；只有圆的 `small`，能点开细看的 `unit`；觉醒的盖着流金），快看 `CardPeek`，细看面板 `CardDetail`；取卡图的唯一入口和卡图背景、没有卡图时的占位 `CardArt`；`components/skin/`：皮肤的一格 `SkinTile`（品质的边、名字、锁，品质的颜色）、获得皮肤的提示 `SkinGain`；`components/talent/`：天赋卡 `TalentCard`、天赋的图标 `TalentBadge`（还没拿到的画成座）、天赋的小牌子 `TalentTip`、一排能点开说明的小图标 `TalentTips`；`components/board/` 是布阵界面共用的布局、拖放（`BoardDrag`，含插入的缝隙区、停顿和牌滑开；要停够才算的区域同一套停顿：插入的缝、冒险的效果牌拖到手牌里的目标上）、压暗和画区域的一层 `ZoneLayer`（角色身上的装备：框画在装备那一小块、判定是整张）：拖动层 `DragLayer`（跟手的小卡、大图、能放的区域和动作名，亮着效果牌的目标时上方一句"对 X 使用 Y"：场上的指上去就有，手牌里的停够了才有）、点选目标的一层 `TargetLayer`（冒险模式；`BuildBoard.start_pick` 是唯一的入口），阵营旗帜；`components/ui/` 是界面控件（共用的颜色和字体 `UiStyle`、画法的小工具 `UiDraw`（一行字居中、菱形、虚线框、斜纹、抖一下）、`UiButton`、只有图标的 `HitButton`、`MenuItem`、盖在页面上的一层 `Modal`、`Dialog`、齿轮菜单 `GameMenu`、`FilterOption`、`TabButton`、"我方 / 对方"的切换 `SideToggle`、阵容码面板 `LineupCodePanel`、手机的安全区 `SafeArea`、金币 `Coin`、代码里搭界面的一行字、金色的标题、蓝底的小牌子、一段说明文字（[b] 是强调）`UiLabel`、搜索框 `SearchBox`、可以点的底板 `TilePanel`（选择框的块、对局记录的一行）、金色标题着色器）
- `scripts/`：`core/`（`CardDB`、关卡 `LevelDB`（分组、按顺序解锁、通关的奖励）、`BattleSim`、加成的标签 `CardTags`；阵容码的读写 `LineupCode`；设置 `GameSettings`、进度存档 `SaveData`（闯关的通关和第一次通关的时间、冒险每一档的战绩、钻石、有的和用着的皮肤）、皮肤 `SkinDB`；对局状态 `RunState` 和它的存和读 `RunStateCodec`、对局设定 `RunConfig`、牌库和抽取 `CardPool`、效果牌 `ItemDB`、天赋 `TalentDB` 和天赋的引擎 `TalentEngine`、天赋、事件、效果牌共用的效果 `RunEffects`、全队的加成 `TeamBonus`、特殊事件 `EventDB`、自动运营的机器人 `RunBot`（打一个回合 `play_round`、代打 `take_over`）、冒险模式的一局 `AdventureRun` 和它的存档 `RunSave`、对局记录 `RunRecord`（文件的规矩 `RecordFiles`）、构造对局 `RunBuild`；游戏的版本和数据的指纹 `GameVersion`；多人的一局 `VersusRun`、配对 `VersusPairing`、拍卖 `VersusAuction`、能看到什么 `VersusView`、存档 `VersusSave`、对局记录 `VersusRecord`、战斗的钟 `VersusClock`，连接 `VersusLink`、`VersusMemoryHub`、`VersusSocket`、`VersusWsHost`、`VersusWsClient`、`VersusHostLink`，线上的 `VersusRelay`、`VersusRelaySocket`、`VersusRelayHost`、`VersusRelayClient`，找房间 `VersusLan`、`VersusBeacon`、`VersusFinder`，协议 `VersusWire`、房主 `VersusHost`、客户端 `VersusClient`；更新公告的数据和"看过"`UpdateNotes`；音效和音乐的播放 `Audio`、什么事放什么 `SoundRules`；JSON 的读写的小工具 `JsonIO`）、`global_var.gd`（场景之间共享的静态变量：是不是手机；开战的阵容由开战的一方交给战斗页面的 `options`）
- `cli/`：GDScript 无头命令，如 `sim.gd`（批量模拟）、`build_theme.gd`（生成主题）、`run_demo.gd`（冒险模式一局的演示）、`adventure_stats.gd`（冒险模式的统计）、`opponents.gd`（列出对手库）、`talent_descs.gd`（填好数的天赋说明，`just talents` 用）、`talent_fit.gd`（天赋的说明按卡面的字数过一遍，`just talent-fit`）、`run_record.gd`（对局记录的概要和重演，`just run-record`）、`run_build.gd`（构造对局，`just run-build`）、`versus_record.gd`（多人的对局记录的概要和重演，`just versus-record`）、`versus_demo.gd` 和 `versus_stats.gd`（多人一局的演示、几百局的统计，共用 `versus_common.gd`）；`common.gd` 是几个命令共用的小工具（胜平负和结束方式的中文、读文件的参数、名字）
- 人机的迭代（分支 `bot-heuristic`，计划 `docs/plans/bot-heuristic.md`，每一轮记在 `docs/plans/bot-heuristic-log.md`）：`VersusRun.brain` 定一个座位用哪个人机（不给时看 `VersusRun.bots`：默认 `RunBot`，开发模式的"新的人机（试玩）"开着时新开的局是 `VersusBot`；开局定下，跟着存档和对局记录走）；新策略 `VersusBot`（`scripts/core/versus_bot.gd`），看牌的眼光是纸面估算 `BotSense`（只看自己的卡面，不试打；Python 的同一份在 `tools/autochess_tools/bots/estimate.py`，两边一起改），一回合的时间的账 `BotClock`（看别人只能走它的 `look`）；`cli/bots/` 是竞技场（`arena.gd`、量强度分的 `yardstick.gd`、冻结的旧版 `past/`），`tools/bots/` 有冻结旧版的 `freeze.sh`、上集群的 `cluster.sh`，统计和曲线在 `tools/autochess_tools/bots/`
- `lab/`（只在探索分支上，不合进 main；Godot 不读）：人机的启发式探索的存档，从 `lab/README.md` 看起：路径 `path.md`（只加不改）、经验 `lessons.md`、给卡牌设计的经验 `design-lessons.md`，现在的策略和小表 `strategy/`、试验里改的牌 `cards.json`、脚本 `tools/`、各批的汇总 `results/`；以前的版本从提交里找
- `assets/`：`cards/<id>.png`（卡图，透明底 512×512，由仓库外的 `../design-workspace/cards/` 生成，不要手改；以后新加的卡没有卡图时，卡面上显示淡显的种族图标）、`items/<id>.png`（卡包的卡图，同样是仓库外的 `../design-workspace/packs/` 生成，不要手改）、`skins/<卡>/<系列>.png`（皮肤的图，仓库外的 `../design-workspace/skins/` 生成，不要手改）、`icon/`（Android 的图标：自适应图标的前景、背景，旧式的一张；项目的图标是仓库根的 `icon.png`，Windows、macOS 的包也用它；都由仓库外的 `../design-workspace/icon/` 合成，角色是星辰法师，不要手改）、`backgrounds/`、`ui/`（主题 `theme.tres`、图标、卡牌边框和法阵、控件贴图、飘字的饰板 `ui/fx/`、冒险模式的图标 `ui/adventure/`、别的效果牌的卡图 `ui/items/`、事件的图标 `ui/events/`、天赋的图标和天赋卡 `ui/talents/`，都由脚本生成）、`fonts/`（子集化的字体和字体变体）、`audio/`（音效 `sfx/`、音乐 `music/`，仓库外的 `../design-workspace/audio/` 生成，不要手改；出处和授权 `CREDITS.md`；换了素材要重量落点 `Audio.PEAKS`）
- `tests/`：测试（入口 `run_tests.gd` 只管调度；逻辑测试共用的 `run_harness.gd`、页面测试（和截图）共用的 `page_harness.gd`、战斗用例的工具 `battle_harness.gd`、临时文件的目录 `test_files.gd`；数据检查 `data_tests.gd`、阵容码 `lineup_code_tests.gd`、对局状态 `run_state_tests.gd`、冒险模式的流程 `adventure_tests.gd`、对局记录 `run_record_tests.gd`、天赋 `talent_tests.gd`、加成的标签 `card_tags_tests.gd`、对着目标用的效果牌 `target_items_tests.gd`、特殊事件 `event_tests.gd`、调试工具 `debug_tools_tests.gd`、多人的一局 `versus_tests.gd`、多人的消息、房主和客户端 `versus_net_tests.gd`、多人的对局记录 `versus_record_tests.gd`、线上联机 `versus_relay_tests.gd`（假中转 `fake_relay.gd`）、音效和音乐 `audio_tests.gd`、战斗用例和规则的单元测试 `battle_tests.gd`、卡面文字 `card_text_tests.gd`、存档 `save_tests.gd`、皮肤 `skin_tests.gd`、回放检查 `replay_tests.gd`、多人的回放 `versus_replay_tests.gd`；只跑几组用环境变量 `TESTS`；冒烟流程 `smoke_tests.gd` 串起各页面测试：科研模式 `sandbox_page_tests.gd`、闯关 `level_page_tests.gd`、图鉴 `book_page_tests.gd`、冒险模式备战页面的商店那一半 `shop_page_tests.gd`、一局的流程（选对手、卡包、重来、天赋、事件、存档、结算页）`adventure_page_tests.gd`、主菜单和对局记录的页面 `records_page_tests.gd`、调试工具的页面 `debug_page_tests.gd`、多人的页面 `versus_page_tests.gd`（和截图共用 `versus_page_harness.gd`）、手机的安全区 `safe_area_tests.gd`）；截图在 `tests/tools/`（入口 `capture.gd`，按组分在 `capture_*.gd`），多人的回放几百场的验证是那里的 `versus_replay.gd`，真的走网络打一局的是 `versus_lan.gd`、经过中转服务的是 `versus_relay.gd`；构造对局的脚本在 `tests/builds/`。规则用例和测试卡在 `tests/cases/`（规则用例只用测试卡，Rust 版共用；阵容码的用例用正式卡），说明见 `tests/README.md`
- `engine/`：Rust 版结算（Cargo 工作区，带 `.gdignore`），和 GDScript 版逐函数对应、逐场一致，说明见 `engine/README.md`
- `tools/`：Python 分析和平衡实验、美术素材生成（uv 管理，带 `.gdignore`；批量模拟通过 Rust 版的 Python 绑定，第一次运行时自动编译），说明见 `tools/README.md`；数值试验（分阶段的阵容搜索）在 `tools/autochess_tools/balance/`，数据在 `tools/balance/`；冒险的对手曲线的模拟也在那里（`tiers.py`、`trial.py`、`pacing.py`，给对手池加阵容的 `enrich.py`，定下来的对手池和曲线在 `tools/balance/adventure/`）；经济系统的估算在 `tools/autochess_tools/economy/`；卡牌觉醒的生成在 `tools/autochess_tools/awaken.py`（觉醒牌只在这里生成）；文档的链接检查 `tools/autochess_tools/doc_links.py`（`just doc-links`）；找摆法 `tools/autochess_tools/arrange.py`（`just arrange`）

## 命令

- 导出：`just export <windows|macos|android> [dev]`（包写到 `build/`，不进 git，文件名带游戏的版本号；不给 `dev` 是玩家版，没有开发者选项；给了是开发版，设置里有开发模式的开关，Windows 另带一个有控制台窗口的 exe；预设在 `export_presets.cfg`，要先装和编辑器同一个版本的导出模板，Android 还要在编辑器设置里填 Java、Android SDK 的路径和调试密钥，发布包默认也用这份调试密钥签）
- 运行：`just run`，在电脑上按手机的样子运行：`just run-phone [窗口大小]`（手机比例的窗口、按手机操作、模拟安全区）；冒险模式的演示：`just run-demo [种子] [回合数] [strong] [难度]`（机器人从第 1 回合打到通关或出局，打印每一步：对手、天赋、事件、开卡包、买卖摆阵、战斗、结算，最后挣到的钻石；中途存读一次并核对）；冒险模式的统计：`just adventure-stats [局数]`（机器人按四种打法各打几百局，每个回合的胜率、生命，出局的回合、通关的比例；只看曲线的形状）；多人：`just versus-demo [种子] [人数]`（人机打完一局，打印每回合的配对、拍卖、结果、名次，中途存读一次并核对，对局记录读回来重演核对）、`just versus-stats [局数] [人数]`（几百局的回合数、出局的回合、一局多久、人机一回合做几步，核对全桌的牌；分几个进程跑，用一半的核心）、`just versus-lan [真人数] [人数] [种子]`（本机起无头的房主和客户端走真的 WebSocket 打一局，另一局中途杀掉客户端、房主再起来，约一分钟，占用本机端口，不在 `just test` 里；改了连接、`VersusSession` 就跑）、`just versus-relay [真人数] [人数] [种子]`（经过本机起的 game-bridge 打两局，一局每一帧晚 150 毫秒，中途换网络、杀掉客户端；约 80 秒，可执行文件用环境变量 `GAME_BRIDGE` 给，默认 `../game-bridge/target/release/game-bridge`；同样改了连接就跑）；对手库：`just opponents [段 …]`（按强度分的段和类别列出来，卡名是中文）；对局记录：`just run-record <文件>`（打印一局的概要；版本和数据指纹都和现在的游戏一样时重演一遍，每回合核对，对不上报是第几回合）；多人的：`just versus-record <文件>`（同样，另报是哪个座位）；构造对局：`just run-build <脚本.json>`（按脚本代打、赢输、做游戏里的操作，写成一份对局记录放进玩家的对局记录目录、标上"留着"；`tests/builds/` 有几份）；测试：`just test`（Godot 的测试约 140 秒，最后跑 Rust 版的测试；说明和维护方法见 `tests/README.md`）；用例的维护：`just record`（重录规则用例的期望值）、`just gen-random`（重新生成冒烟用例里的随机对局）、`just levels`（枚举关卡的全部解写进冒烟用例）；文档的链接检查：`just doc-links`（相对链接、锚点、反引号里的仓库内路径、代码里写的 `docs/` 路径；存档里断的单独列出）
- Rust 版：`just rs-test`（测试，含共用用例）、`just rs-check`（`cargo fmt --check` 和 `cargo clippy`，含 Python 绑定，警告当错误）
- 批量模拟：`just sim <输入.jsonl> <输出.jsonl> [--cards <额外卡牌.json>] [--trace] [--threads N]`（Rust 版，单线程约 57 万场/秒，默认用全部核心）；`just sim-godot`（Godot 版 `cli/sim.gd`，格式相同，单进程约 4300 场/秒，`--log` 带事件日志）
- 对拍和测速：`just diff-sim [场数] [--cards 额外卡牌.json]`（同一批随机对局分别用 Godot 和 Rust 跑，逐场比较，默认 100 万场）、`just bench`；`just rs-build` 构建 Rust 版的命令行并更新 Python 绑定（`sim`、`diff-sim`、`bench` 会自动先做）
- 人机的竞技场：`just bot-arena <名字> <一桌，如 base*4,human*4> [局数] [第一个种子]`（明细写到 `tools/bots/runs/`，不进 git；两种各一半时对调座位成对比较）、`just bot-report <名字> …`（统计，另写一页曲线）、`just bot-calibrate <名字> …`（拿这些局的胜负校准纸面估算的分量，卡牌、装备的数值改了要重校；只打印）、`just bot-hindsight <名字> <回合>`（事后回看：刷到过的牌最好能凑成什么，差在没刷到、没买还是没留住；明细要用环境变量 `ARENA_TRACE=1` 跑）
- 关卡检查：`just level-check [关卡文件.json]`；找摆法：`just arrange "<敌方阵容码>" "<我方的牌>" [--slots N]`（我方所有不同的摆法都打一遍，能赢的占多少、是哪些；出题用，见 `tools/README.md`）；回放时长：`just replay-time [场数] [--stars 1,2] [--awakened]`（1 倍速，随机对局的平均、P90、各段落和最长的时点；`--awakened` 角色都换成觉醒版，阵容一一对应）；多人的回放：`just versus-replay [场数] [种子] [cases]`（每场定位到十来个时刻，和从头看到那一刻的比，另有封顶的一场，再量四场的时长要多久；给 `cases` 改跑规则用例和冒烟用例；改了 `battle_manager.gd` 的流程就跑几百场）；数值试验：`just balance <模块> [参数]`（`run` 六个阶段的阵容搜索、`check` 复核一张卡、`compare` 比较报告、`sheet` 读写试验表，流程见 `tools/README.md`）；经济系统：`just economy <模块> [参数]`（`export` 把游戏要用的数写成 `data/economy.json` 和 `data/versus_economy.json`，改了经济表要重跑，测试会核对；`price` 给均衡阵容算期望花费和凑齐的回合，`report` 做成一页图表，读 `docs/design/economic-system.xlsx`）；卡牌觉醒：`just awaken`（按方案写觉醒牌 `data/awakened.json`、测试核对卡面用的 `tests/cases/awakened_texts.json` 和设计表的"觉醒"页），按金币约束的搜索是 `just balance gold run/report <回合>`，整局模拟是 `just balance lobby run/report/check`（演化、出报告、定点检查一处数据改动，用法见 `tools/README.md`）；卡牌设计表：`just workbook`（改了卡牌数据、卡名、卡图之后重跑，测试会核对）；天赋的实装表：`just talents`（改了天赋的数据或文字之后重跑，测试会核对）；天赋的说明按卡面过一遍：`just talent-fit`（按选天赋时 PC、手机上天赋卡的大小，列出放不下的和正好占满的）；Python 检查：`just tools-check`
- 美术素材：`just fonts`（字体子集）、`just art`（图标、卡框、法阵、控件贴图、飘字饰板，之后重建主题）、`just theme`（只重建主题）；截图：`just shots <目录> [宽度] [高度] [nosafe]`（需要窗口；环境变量 `SHOTS` 给了组名时只截那一组，见 `tests/README.md`；画在固定大小的视口里，手机宽度 2376 也是原尺寸，按样稿模拟手机的安全区，给 `nosafe` 不模拟）。规范见 `docs/design/art-direction.md`
- Godot：`/Applications/Godot.app/Contents/MacOS/Godot`（`justfile` 里可用环境变量 `GODOT` 覆盖）
- 无头脚本：`... --headless --path . --script <file.gd>`
  - 脚本 `extends SceneTree`；
  - 跑战斗直接用 `BattleSim.simulate(p1, p2)`，不需要场景（测试工具见 `tests/battle_harness.gd`）。

## 文档（索引见 `docs/README.md`）

- `docs/decisions.md`：决策记录，定了什么、为什么（规则以设计文档为准）
- `docs/roadmap.md`：路线图和功能待办
- `docs/design/`：理念 `game-design.md`；规则 `battle-rules.md`、`adventure.md`、`versus.md`（多人，含做法）、`economy.md`（数字在 `economic-system.xlsx`）、`awakening.md`、`lineup-code.md`、`save-data.md`；美术 `art-direction.md`、界面 `ui.md`；卡牌数值 `card-design.md`、调数值的经验 `balance-notes.md`；`*-report-*` 是带时效的快照
- `docs/takeover/`：接手调查快照，不再更新
- `docs/plans/`：进行中和没做的计划；做完的在 `docs/plans/archive/`（存档）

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
- 新增皮肤：`data/skins.json` 加一行（字段见 `data/README.md`），新系列在 `i18n/data.csv` 加 `skin.<系列>`，图放 `assets/skins/<卡>/<系列>.png`（仓库外的设计工作区定稿，用户看过再放进来）；测试的数据检查核对卡、图、翻译。
- 调试的入口（冒险的调试控制台、图鉴皮肤分区的"钻石 +100""钻石清零"和细看里的"解锁 / 收回"这张皮肤）只看 `GameSettings.dev_mode`（设置里的开发模式，默认关；玩家版的包里没有这个开关、读设置时也当作关，开发版的包和编辑器里有，`GameSettings.dev_available`）；测试、截图里要用的地方自己打开。调试的每一项都是一步正常的操作，记进对局记录（文件头记 `debug`），重演照样对得上。
- 存档在 `user://`（目录 `magicqueue`），文件和字段见 `docs/design/save-data.md`（含对局记录 `records/adventure/`、`records/versus/`）；改存档格式时按那里的规则升版本，改了对局记录的结构 `RunRecord.FORMAT` 加一。测试和截图的临时文件放在带进程号的目录里（`user://test_<进程号>/`、`capture_<进程号>/`，`tests/test_files.gd`），两个进程同时跑不会互相覆盖，不读写玩家的存档。
- 游戏的版本 `x.y.z` 在项目设置里（`application/config/version`），手动改：每个阶段性成果加中间一位，中间的试玩包加最后一位；阶段性的版本打 tag（`v0.2.0`）；还在试的版本后面加 `-alpha`；现在是 0.4.0-alpha。改版本号时在更新公告 `data/update_notes.json` 里加一项（`-alpha` 和正式版用同一项，测试核对现在的版本有一项）。
- 协议暂定：代码 AGPL-3.0-or-later，美术/数据/文档 CC BY-SA 4.0；`assets/audio/` 的音效和音乐是外来素材加工的，不在里面（`assets/audio/CREDITS.md`）。
- 开发流程：阶段性任务先在 `docs/plans/` 写计划，用户确认后开 issue，在分支上开发，通过 PR 合并；小修改直接提交到 main。
- 每次开 PR 之前检查文档：`AGENTS.md`、`PROCESS.md` 和 `docs/` 下的活文档，删掉过时内容，同步代码改动，更新进度。
- 活文档和决策记录只保留现行内容：改了就直接改写，不保留新旧对照，以前的版本查 git 历史。做完的计划（挪进 `docs/plans/archive/`）、`docs/takeover/`、带时效的报告是存档，不改正文。
- 文档按三层分工：理念（`game-design.md`）、规则（各份设计文档）、来由（`decisions.md`）；同一件事只在一处写全，别处指过去。
- 阶段 PR 开之前先给用户审（推分支、汇报改动和验证方法），审过再开 PR。
- 小修改（文档、计划等）可以直接提交并推送到 main，不必逐次确认（这一条优先于用户级配置里“提交前先确认”的默认规则）；阶段任务的 PR 合并、破坏性操作之前，先征得用户同意。
- commit 信息用中文简述，不加 AI 署名。
- 改战斗规则：先改 GDScript 版，`just record` 重录用例并逐条核对；规则或事件格式变了 `BattleSim.VERSION` 加一；再照着改 Rust 版的同名函数和 `VERSION`，`just rs-test` 通过，`just diff-sim` 零差异（见 `engine/README.md`）。
- 结构、约定或决策变化时，同步更新本文件。
