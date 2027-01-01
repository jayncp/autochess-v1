"""事后回看：一个座位打到某个回合，同样的金币和人数，最好能凑成什么，和它实际凑的差多少、差在哪。

用法：uv run python -m autochess_tools.bots.hindsight <明细的名字> <回合> [几个座位，默认 36] [爬山几步，默认 330]
明细要用 ARENA_TRACE=1 跑；均衡阵容读 tools/balance/runs/tiers（只在本机有）。约一分半。
一级一级放宽能用的牌，各爬山找最好的：手里的 → 买过的 → 刷到过的（每张最多用见过的张数）→ 什么都有。
得分是对 80 套对手的胜率，一半均衡阵容、一半同回合别人的真阵容；找的时候用的是另外 60 套。
是上限：回看的人知道以后会刷到什么，真打时不知道。
"""

import json
import os
import sys
from collections import Counter, defaultdict
from multiprocessing import Pool
from typing import Any

import numpy as np

from autochess_tools.bots.estimate import worth
from autochess_tools.bots.rating import encode, engine
from autochess_tools.bots.report import AWAKENED, CARDS, base, load
from autochess_tools.data import REPO

type Lineup = list[list[str]]
TIERS = REPO / "tools" / "balance" / "runs" / "tiers"
LEVELS = ("手里的", "买过的", "刷到过的", "什么都有")
TRIES = 28
PROCS = 6


def copies(lineup: Lineup) -> Counter[str]:
    out: Counter[str] = Counter()
    for unit in lineup:
        for c in filter(None, unit):
            out[base(c)] += 3 if c.endswith(AWAKENED) else 1
    return out


def price(lineup: Lineup) -> int:
    return sum(CARDS[c]["star"] * n for c, n in copies(lineup).items())


def score(lineups: list[Lineup], foes: np.ndarray) -> np.ndarray:
    return engine().cross(np.ascontiguousarray(encode(lineups)), foes).mean(1)


def change(
    lineup: Lineup, case: dict[str, Any], stock: dict[str, int] | None, rng: np.random.Generator
) -> Lineup | None:
    """随便改一两处；牌不够、太贵是 None。"""
    allowed = [c for c in CARDS if stock is None or stock.get(c)]
    units = [c for c in allowed if CARDS[c]["type"] == "character"]
    gear = ["", *(c for c in allowed if CARDS[c]["type"] == "equipment")]
    out = [list(u) for u in lineup]
    for _ in range(1 + (rng.random() < 0.45) + (rng.random() < 0.2)):
        i, j = rng.integers(len(out), size=2)
        kind = rng.random()
        if kind < 0.3:
            out[i][0] = str(rng.choice(units))
        elif kind < 0.55:
            out[i][1] = str(rng.choice(gear))
        elif kind < 0.65:
            out[i], out[j] = out[j], out[i]
        elif kind < 0.75:
            out[i][1], out[j][1] = out[j][1], out[i][1]
        elif kind < 0.82:
            out.insert(j, out.pop(i))
        elif kind < 0.92:
            plain = base(out[i][0])
            out[i][0] = plain if out[i][0] != plain else plain + AWAKENED
        elif len(out) < case["slots"]:
            out.insert(j, [str(rng.choice(units)), ""])
    if price(out) > case["budget"] or stock is not None and any(n > stock.get(c, 0) for c, n in copies(out).items()):
        return None
    return out


def climb(
    start: Lineup, case: dict[str, Any], stock: dict[str, int] | None, steps: int, rng: np.random.Generator
) -> Lineup:
    now, top = start, score([start], case["train"])[0]
    for _ in range(steps):
        trials = [x for x in (change(now, case, stock, rng) for _ in range(TRIES)) if x]
        if trials:
            values = score(trials, case["train"])
            if values.max() >= top:
                now, top = trials[int(values.argmax())], values.max()
    return now


def solve(job: tuple[list[dict[str, Any]], int, int]) -> list[tuple[dict[str, Lineup], np.ndarray]]:
    cases, steps, seed = job
    rng = np.random.default_rng(seed)
    out = []
    for case in cases:
        found = {"实际": case["lineup"]}
        now = case["lineup"]
        for level, stock in zip(LEVELS, (case["own"], case["got"], case["seen"], None), strict=True):
            if stock is None:  # 另从几套均衡阵容出发
                starts = [now, *[x for x in case["ideal"] if price(x) <= case["budget"]][:5]]
                ends = [climb(x, case, None, steps // len(starts), rng) for x in starts]
                now = ends[int(score(ends, case["train"]).argmax())]
            else:
                now = climb(now, case, stock, steps, rng)
            found[level] = now
        out.append((found, score(list(found.values()), case["test"])))
    return out


def gather(run: str, turn: int, count: int) -> list[dict[str, Any]]:
    games = defaultdict(list)
    for r in load(run):
        if r["t"] == "turn" and r["turn"] <= turn:
            games[r["seed"], r["swap"], r["seat"]].append(r)
    known = {""} | set(engine().ids())
    clean = [
        g
        for g in games.values()
        if g[-1]["turn"] == turn and {c for r in g for u in r["lineup"] + r["hand"] for c in u} <= known
    ]
    rng = np.random.default_rng(1)
    out = []
    for k in rng.permutation(len(clean))[:count]:
        rows, last = clean[k], clean[k][-1]
        own = copies(last["lineup"] + last["hand"])
        got = Counter(c for r in rows for c in r["got"]) | own
        seen = Counter(c for r in rows for c in r["show"]) | got
        budget, slots = price(last["lineup"] + last["hand"]) + last["left"], min(7, last["level"])
        tier = min(TIERS.glob(f"{max(slots, 4)}-?-*.json"), key=lambda p: abs(int(p.stem.split("-")[2]) - budget))
        state = json.loads(tier.read_text())
        weights = np.array([w for _, w in state["mix"]])
        ideal = [state["pool"][state["mix"][i][0]] for i in rng.choice(len(weights), 70, p=weights / weights.sum())]
        field = [clean[i][-1]["lineup"] for i in rng.permutation(len(clean))[:70]]
        out.append(
            {
                "lineup": last["lineup"], "own": own, "got": got, "seen": seen,
                "budget": budget, "slots": slots, "ideal": ideal[:30],
                "train": encode(ideal[:30] + field[:30]), "test": encode(ideal[30:] + field[30:]),
            }
        )  # fmt: skip
    return out


def main() -> None:
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    numbers = [int(x) for x in sys.argv[2:]]
    turn, count, steps = (*numbers, *(36, 330)[len(numbers) - 1 :])
    cases = gather(sys.argv[1], turn, count)
    os.environ["RAYON_NUM_THREADS"] = "1"  # 进程已经占满核心了
    with Pool(PROCS) as pool:
        found = [x for part in pool.map(solve, [(cases[i::PROCS], steps, i) for i in range(PROCS)]) for x in part]
    table = np.array([scores for _, scores in found])
    print(f"{sys.argv[1]} 第 {turn} 回合，{len(found)} 个座位，平均 {np.mean([c['budget'] for c in cases]):.0f} 金币")
    for k, level in enumerate(("实际", *LEVELS)):
        awake = np.mean([sum(u.endswith(AWAKENED) for u, _ in x[level]) for x, _ in found])
        fooled = np.mean([worth(x[level]) < worth(x["实际"]) for x, _ in found])
        note = f"，估算以为不如实际的 {fooled:.0%}" if k else ""
        print(f"  {level}：得分 {table[:, k].mean():.3f}，觉醒 {awake:.1f} 张{note}")
    gaps = np.diff(table, axis=1)
    for title, gap in zip(("手里没摆好", "买过没留住", "刷到没买", "没刷到"), gaps.T, strict=True):
        print(f"  {title} {gap.mean():.3f} ±{gap.std() / len(gap) ** 0.5:.3f}")


if __name__ == "__main__":
    main()
