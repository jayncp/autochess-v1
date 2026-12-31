# 魔法队列（autochess-v1）

用 Godot 4.7 制作的卡牌自走棋。

- 双方各排一个最多 7 人的队列，每个角色可以带 1 件装备，开战后按顺序自动交战，只有队首互相攻击。
- 游戏只有"战斗力"一个数值，既是攻击也是生命。
- 战斗没有随机，胜负取决于构筑和站位。

项目重启后持续开发中：战斗核心、1★–5★ 共 144 张卡（87 张角色、57 件装备）和它们的卡图、界面、战斗特效和回放节奏、设置和存档、卡牌觉醒、单人的冒险模式、教学关、音效和音乐已完成；接下来是天赋。

## 现状

- **可玩**：
  - 科研模式：自由摆双方阵容对战；
  - 闯关：十个教学关，按顺序解锁（解谜关还没有）；
  - 图鉴（可以切到觉醒版）；
  - 冒险：三档难度，从第 1 回合买牌、摆阵、选对手，打到通关或出局；天赋、特殊事件、觉醒；保存并退出、对局记录；
  - 战斗演出，支持变速和跳过；
  - 设置：默认速度、默认紧凑模式、存档位置、清除闯关记录。
- **未实现**：解谜关、局域网对战。
- **计划**：见 [docs/roadmap.md](docs/roadmap.md)；设计见 [docs/design/](docs/design/game-design.md)；文档索引见 [docs/README.md](docs/README.md)。

## 运行

用 Godot 4.7 打开本目录并运行主场景，或在命令行执行：

```sh
godot --path .
```

装了 [just](https://github.com/casey/just) 的话：`just run` 运行，`just test` 跑测试（说明见 [tests/README.md](tests/README.md)）。

## 协议

| 内容 | 协议 |
|---|---|
| 代码：GDScript、场景与工程配置、工具脚本 | [AGPL-3.0-or-later](LICENSE) |
| 美术资源（`assets/` 下的图片）、卡牌与关卡数据、文档（`docs/`） | [CC BY-SA 4.0](LICENSES/CC-BY-SA-4.0.txt) |
| 音效和音乐（`assets/audio/`） | 不在 CC BY-SA 4.0 里，出处和各自的授权见 [CREDITS.md](assets/audio/CREDITS.md) |
| 字体 Noto Sans SC、Noto Serif SC（`assets/fonts/`，按常用字子集化） | [SIL OFL 1.1](assets/fonts/OFL.txt)，© Adobe |

- 卡牌与关卡数据在 `data/`，翻译表在 `i18n/`，都按数据适用 CC BY-SA 4.0。
- 卡图和背景由 AI 辅助生成，并经过人工处理。卡框、法阵、图标、界面贴图由 `tools/autochess_tools/art/` 的脚本生成。

Copyright © 2025–2026 jayncp
