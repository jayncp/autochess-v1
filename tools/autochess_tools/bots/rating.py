"""批量量阵容的强度分（Rust 版结算），给离线找规律用；刻度同竞技场的尺子 cli/bots/yardstick.gd。

人机对局时不用它：找到的规律写成规则（scripts/core/versus_bot.gd）。不认标签（天赋给的加成）。
"""

import json
from functools import cache

import numpy as np
import numpy.typing as npt
from autochess_engine import Engine

from autochess_tools.data import REPO

LOW, WIDTH, BINS = -32.0, 2.0, 22
SAMPLE = 12
type Ids = npt.NDArray[np.int32]


@cache
def engine() -> Engine:
    return Engine(str(REPO / "data" / "cards.json"), (REPO / "data" / "awakened.json").read_text(encoding="utf-8"))


@cache
def index() -> dict[str, int]:
    return {card: i for i, card in enumerate(engine().ids())}


def encode(lineups: list[list[list[str]]]) -> Ids:
    """[[角色, 装备] …] 变成编号，不够 7 位的补 -1；衍生的装备（成长装备）当没带。"""
    out = np.full((len(lineups), 7, 2), -1, np.int32)
    at = index()
    for i, lineup in enumerate(lineups):
        for k, (unit, equip) in enumerate(lineup):
            out[i, k] = at[unit], at.get(equip, -1)
    return out


def parse(code: str) -> list[list[str]]:
    """对手库的阵容码（英文 id，觉醒的带 *）。"""
    units = []
    for part in code.split(" / "):
        unit, _, equip = part.partition("+")
        units.append([unit.replace("*", "_awakened"), equip])
    return units


@cache
def library() -> tuple[Ids, npt.NDArray[np.float64]]:
    rows = json.loads((REPO / "data" / "opponents.json").read_text(encoding="utf-8"))
    return encode([parse(r["code"]) for r in rows]), np.array([r["rating"] for r in rows])


@cache
def ladder() -> Ids:
    """每一格取 SAMPLE 套，按格子从低到高排。

    最上面接两格对手库没有的：7 人、价值 85 和 105 的均衡阵容（只在本机有的搜索结果）。
    """
    codes, ratings = library()
    bins = np.clip(((ratings - LOW) / WIDTH).astype(int), 0, BINS - 3)
    picks = []
    for b in range(BINS - 2):
        at = np.flatnonzero(bins == b)
        if len(at):
            picks.append(codes[at[np.linspace(0, len(at) - 1, SAMPLE).astype(int)]])
        else:
            picks.append(picks[-1] if picks else codes[:SAMPLE])
    for budget in (85, 105):
        state = json.loads((REPO / "tools" / "balance" / "runs" / "tiers" / f"7-5-{budget}.json").read_text())
        top = sorted(state["mix"], key=lambda m: -m[1])[:SAMPLE]
        picks.append(encode([state["pool"][k] for k, _ in top]))
    return np.concatenate(picks)


def rate(lineups: Ids) -> npt.NDArray[np.float64]:
    wins = engine().cross(np.ascontiguousarray(lineups), ladder())
    return LOW + WIDTH * wins.reshape(len(lineups), BINS, SAMPLE).mean(2).sum(1)
