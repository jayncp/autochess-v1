# 人机的启发式探索

这个目录只在探索分支上，不合进 main。游戏要用的部分定下来之后，在从 main 开的开发分支上另做；main 有改动就往这边合。最新的一份只留现在的版本，以前的从提交里找（`git log -- lab/strategy`、`git log -- lab/cards.json`）。Godot 不读这个目录（`.gdignore`）。

| | |
|---|---|
| [report-2027-01.md](report-2027-01.md) | 阶段性报告：做了什么、走错的路、定稿的结果、怎么实装 |
| [path.md](path.md) | 路径：按时间，每一轮试了什么、结果、为什么转向。只加不改 |
| [lessons.md](lessons.md) | 经验：结论、证据、条件、状态；推翻了的留着 |
| [design-lessons.md](design-lessons.md) | 对卡牌设计有用的结论 |
| `strategy/` | 现在的策略：`versus_bot.gd`、`bot_sense.gd`、`bot_clock.gd`，学出来的小表 `bot_table.json`，竞技场的改动 `arena.patch` |
| `cards.json` | 试验里和 main 不一样的牌（整行），普通的和觉醒的都在 |
| `tools/` | 训练、分析的脚本，各批跑的命令 |
| `results/` | 各批结果的文字汇总，文件名的头两位是 path.md 的节号 |

## 不在仓库里的

- 对局明细（`tools/bots/runs/`，几个 GB）：按 `tools/` 里各批的命令、种子能重跑出一样的。
- 训练数据（100 多 MB）：`tools/marg2.py` 从明细生成。
- 均衡搜索的结果：`just balance tiers run` 重搜。

## 怎么跑一版

1. 拷一份项目到 `/tmp/bot-lab/<名字>`，把 `strategy/` 的文件放进 `scripts/core/`（小表叫 `bot_table.json`，参数 `book` 是几就读 `bot_table<几>.json`，1 是没有数字的），打上 `arena.patch`，换上改的牌。
2. 改了牌要重学小表：`marg2.py` 生成换牌数据 → `export.py` 学成表。约 5 分钟。
3. `cl.sh` 上集群跑混桌、全桌；每批从没用过的种子开始。
4. `fin.py` 看各流派的名次、前四率、登顶率（带误差），`accept.py` 对照验收线，`pair.py` 看成对比较。

脚本是探索时随手写的，能重跑，没有按项目的规矩整理；路径统一写成 `/tmp/bot-lab`。

三档难度的参数在 path.md 第 17 节。定稿时量流派用的是带性格的全桌：`mind:cores=1/core_fond=1.6/looks=1/nerve=0/versus=1.0/table=0.5/book=6`；备牌再加 `reserve=2/stock_up=1.0`。

## 已用过的种子

到 69999 的见 `docs/plans/bot-heuristic-log.md`。这里用的：70001（全桌对照，每版都用同一批）、71001、80001、84001、85001、86001、91001、93001、95001、97001、98501、99001、101001、110001、112001、120001、122001、130001、132001、140001 到 220001（每批加 10000）、222001 到 227001。
