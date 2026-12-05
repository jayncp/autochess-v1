"""把经济表里游戏要用的数写成 data/economy.json（游戏读不了 Excel；字段见 data/README.md）。

用法（在 tools/ 下）：
  uv run --group balance python -m autochess_tools.economy.export [经济表.xlsx]
默认读 docs/design/economic-system.xlsx。改了表格之后重跑；tests/test_economy.py 核对两边一样。

只导出单人要用的：各等级的星级概率、上阵人数、升级经验，各星级每种牌几张，商店的格子，
初始金币、每回合金币和经验、刷新价格、卖出价格、利息。多人才用的（连胜连败、拍卖、扣血、天赋折合的金币）不导出。
利息在表里是几档（满 10 / 20 / 30 给 1 / 2 / 3），游戏里写成"每满几金币给 1 个、最多几个"，
所以表里的档要是这个样子（第 k 档是 k 倍的金币给 k 个），不是就报错。
"""

import json
import sys
from pathlib import Path

from autochess_tools import data
from autochess_tools.economy.model import KINDS, WORKBOOK, Economy, load

PATH = data.REPO / "data" / "economy.json"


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
        "sell": eco.sell,
        "interest_step": step,
        "interest_cap": cap,
    }


def to_json(values: dict) -> str:
    """一个字段一行；各等级的概率一级一行。"""
    lines = []
    for key, value in values.items():
        if key == "odds":
            rows = ",\n".join(f"    {json.dumps(row)}" for row in value)
            lines.append(f'  "{key}": [\n{rows}\n  ]')
        else:
            lines.append(f'  "{key}": {json.dumps(value)}')
    return "{\n" + ",\n".join(lines) + "\n}\n"


if __name__ == "__main__":
    book = Path(sys.argv[1]) if len(sys.argv) > 1 else WORKBOOK
    PATH.write_text(to_json(economy(load(book))), encoding="utf-8")
    print(f"{PATH.relative_to(data.REPO)}：从 {book.name} 导出")
