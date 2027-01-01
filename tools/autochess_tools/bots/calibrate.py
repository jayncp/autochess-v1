"""拿竞技场里真打出来的胜负校准纸面估算的分量（estimate.py、scripts/core/bot_sense.gd）。

用法：uv run python -m autochess_tools.bots.calibrate <明细的名字> …（tools/bots/runs/ 里的，几百局全桌的就够）
同一场的两套阵容各估一个数，差多少对应多大胜率（逻辑回归）；分量往现在的值收，三分之一的种子留着验证。
打印每个分量从多少到多少，和修正估算的差之后各路还偏多少胜率；不改文件，改了两边要一起改、再拿新种子成对比较：
离线更准不等于会挑牌。卡牌、装备的数值改了要重新校。
"""

import json
import sys
from multiprocessing import Pool
from typing import Any

import numpy as np

from autochess_tools.bots import estimate as E
from autochess_tools.bots.report import ROUTES, load
from autochess_tools.data import REPO

TURNS = range(7, 21)
# 往现在的值收多紧；迭代几次
RIDGE = 0.002
ROUNDS = 12
BODY = list(E.BODY)[1:]
LABELS = [*BODY, *E.HITS, *E.BLOWS, "TALL", "BLOW", "BLOW_SHARE"]
START = np.array([*[E.BODY[k] for k in BODY], *E.HITS.values(), *E.BLOWS.values(), E.TALL, E.BLOW, E.BLOW_SHARE])


def fights(run: str) -> list[tuple[Any, ...]]:
    """每一场一项：(种子, 前一个赢没赢, 两边的人数、特征、走哪一路)。平局不要。"""
    known = {c["id"] for f in ("cards", "awakened") for c in json.loads((REPO / "data" / f"{f}.json").read_text())}
    rows = {}
    for r in load(run):  # 带成长装备的不要：每个回合数都在变，估不了
        if r["t"] == "turn" and r["turn"] in TURNS and {c for u in r["lineup"] for c in u if c} <= known:
            rows[r["seed"], r["swap"], r["turn"], r["seat"]] = r
    out = []
    for (seed, swap, turn, seat), a in rows.items():
        b = rows.get((seed, swap, turn, a["foe"]))
        if b and b["foe"] == seat and seat < a["foe"] and a["result"] != "draw" and a["lineup"] and b["lineup"]:
            out.append((seed, a["result"] == "win", *side(a), *side(b)))
    return out


def side(row: dict[str, Any]) -> tuple[Any, ...]:
    return len(row["lineup"]), *E.features(row["lineup"]), row["route"]


def log_worth(w: np.ndarray, n: np.ndarray, parts: np.ndarray, body: np.ndarray) -> np.ndarray:
    """estimate.worth 的对数，一次算一批。"""
    grow, hits, blows = np.split(w[:-3], [len(BODY), len(BODY) + len(E.HITS)])
    height, base, share = w[-3:]
    blow = base + share * body[:, :, 0].sum(1) / n
    cap = height * blow[:, None]
    tall = (np.array(E.PLACE) * cap * np.log1p(body @ np.r_[1, grow] / cap)).sum(1)
    return np.log(1 + tall + parts[:, : len(hits)] @ hits + blow * (parts[:, len(hits) :] @ blows))


def main() -> None:
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    with Pool(6) as pool:
        rows = [row for run in pool.map(fights, sys.argv[1:]) for row in run]
    seed, won, n1, p1, b1, r1, n2, p2, b2, r2 = (np.array(c) for c in zip(*rows, strict=True))
    train = seed % 3 != 0

    def logit(x: np.ndarray) -> np.ndarray:  # x：各分量乘 e 的几次方，最后一个是差换成胜率的陡度
        w = START * np.exp(x[:-1])
        return np.exp(x[-1]) * (log_worth(w, n1, p1, b1) - log_worth(w, n2, p2, b2))

    def solve(free: np.ndarray) -> np.ndarray:
        """加权最小二乘迭代；free 是哪几个能动。"""
        x = np.r_[np.zeros(len(START)), np.log(4.0)]
        ridge = np.diag(np.r_[np.full(len(START), RIDGE), 0.0])[np.ix_(free, free)] * train.sum()
        for _ in range(ROUNDS):
            d = logit(x)
            p = 1 / (1 + np.exp(-d))
            slope = np.column_stack([(logit(x + 1e-4 * np.eye(len(x))[k]) - d) / 1e-4 for k in free])[train]
            weight = (p * (1 - p))[train]
            push = slope.T @ (won - p)[train] - ridge @ x[free]
            x[free] += np.clip(np.linalg.solve(slope.T @ (weight[:, None] * slope) + ridge, push), -0.3, 0.3)
        return x

    print(f"{len(won)} 场，{(~train).sum()} 场留着验证")
    for title, x in (
        ("现在", solve(np.array([len(START)]))),
        ("校准", solve(np.arange(len(START) + 1))),
    ):
        d = logit(x)
        p = 1 / (1 + np.exp(-d))
        loss = -np.log(np.where(won, p, 1 - p))[~train].mean()
        lean = []
        for k, route in enumerate(ROUTES):
            sign = ((r1 == k) * 1 - (r2 == k) * 1)[~train]
            lean.append(f"{route} {((won - p)[~train] * sign).sum() / max(1, np.abs(sign).sum()):+.1%}")
        print(f"{title}：验证的损失 {loss:.4f}，猜对 {((d > 0) == won)[~train].mean():.1%}")
        print(f"  各路实际比估的多赢：{'，'.join(lean)}")
    for label, old, new in zip(LABELS, START, START * np.exp(x[:-1]), strict=True):
        print(f"  {label:15}{old:6.2f} → {new:5.2f}")


if __name__ == "__main__":
    main()
