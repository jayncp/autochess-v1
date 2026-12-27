"""把经济表里游戏要用的数写成 data/economy.json 和 data/versus_economy.json。
游戏读不了 Excel；字段见 data/README.md。

用法（在 tools/ 下）：
  uv run --group balance python -m autochess_tools.economy.export [经济表.xlsx]
默认读 docs/design/economic-system.xlsx。改了表格之后重跑；tests/test_economy.py 核对两边一样。

economy.json 是单人、多人共用的（它算在冒险的数据指纹里，多人的数不要加进来）：
各等级的星级概率、上阵人数、升级经验，各星级每种牌几张，商店的格子，初始金币、每回合金币和经验、刷新价格、卖出价格、利息。
versus_economy.json 是多人才用的（PVP 页）：生命、人数、扣生命、赢一场、连胜连败、拍卖、天赋的回合和品质。
只给估算工具用的（天赋折合的金币）不导出。
利息在表里是几档（满 10 / 20 / 30 给 1 / 2 / 3），游戏里写成"每满几金币给 1 个、最多几个"，
所以表里的档要是这个样子（第 k 档是 k 倍的金币给 k 个），不是就报错。
"""

import json
import sys
from pathlib import Path

from autochess_tools import data
from autochess_tools.economy.model import KINDS, WORKBOOK, Economy, load

PATH = data.REPO / "data" / "economy.json"
VERSUS_PATH = data.REPO / "data" / "versus_economy.json"


def interest(eco: Economy) -> tuple[int, int]:
    """利息的档写成（每满几金币给 1 个, 最多几个）。"""
    step = eco.interest[0][0]
    expected = tuple((step * k, k) for k in range(1, len(eco.interest) + 1))
    assert eco.interest == expected, f"利息的档要是每满 {step} 金币给 1 个：{eco.interest}"
    return step, len(eco.interest)


def economy(eco: Economy) -> dict:
    step, cap = interest(eco)
    return {
        "odds": [list(odds) for odds in eco.odds],
        "slots": list(eco.slots),
        "xp": list(eco.xp),
        "copies": dict(zip(KINDS, (list(c) for c in eco.copies), strict=True)),
        "shop": dict(zip(KINDS, eco.shop, strict=True)),
        "start_gold": eco.start_gold,
        "round_gold": eco.round_gold,
        "round_xp": eco.round_xp,
        "refresh": eco.refresh,
        "interest_step": step,
        "interest_cap": cap,
    }


def versus(eco: Economy) -> dict:
    turn, base, unit = eco.damage
    wins, losses = eco.streaks
    return {
        "life": eco.life,
        "players": list(eco.players),
        "damage": {"turn": turn, "base": base, "unit": unit},
        "win_gold": eco.win_gold,
        "win_streak": list(wins),
        "loss_streak": list(losses),
        "auctions": [{"turn": turn, "type": KINDS[kind], "star": star} for turn, kind, star in eco.auctions],
        "talent_turns": list(eco.talents),
        "talent_orders": [{"order": list(order), "chance": chance} for chance, order in eco.talent_orders],
    }


def to_json(values: dict) -> str:
    """一个字段一行；各等级的概率一级一行，拍卖、天赋的品质一项一行。"""
    lines = []
    for key, value in values.items():
        if key in ("odds", "auctions", "talent_orders"):
            rows = ",\n".join(f"    {json.dumps(row)}" for row in value)
            lines.append(f'  "{key}": [\n{rows}\n  ]')
        else:
            lines.append(f'  "{key}": {json.dumps(value)}')
    return "{\n" + ",\n".join(lines) + "\n}\n"


if __name__ == "__main__":
    book = Path(sys.argv[1]) if len(sys.argv) > 1 else WORKBOOK
    eco = load(book)
    for path, values in ((PATH, economy(eco)), (VERSUS_PATH, versus(eco))):
        path.write_text(to_json(values), encoding="utf-8")
        print(f"{path.relative_to(data.REPO)}：从 {book.name} 导出")
