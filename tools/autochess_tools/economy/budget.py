"""标定各回合的预算：期望花费多少的阵容，平均在这个回合凑齐。按金币约束的搜索用它限定每个回合档能用的阵容。

用法（在 tools/ 下）：
  uv run --group balance python -m autochess_tools.economy.budget [--lineups N] [--runs N] [--workers N]

做法：随机取一批花费从低到高的阵容（带觉醒的），每套照规则按回合发钱模拟（economy.model.simulate，
存钱的几种打法里取平均最快的），得到"期望花费 → 凑齐的回合"的一批点；
每个回合档用附近的点拟合一条直线，读出这个回合的花费。
结果写到 balance/budgets.json（balance/gold.py 读它）。改了经济表之后要重跑。
"""

import argparse
import json
import os
import random
import statistics
from concurrent.futures import ProcessPoolExecutor

import numpy as np

from autochess_tools.awaken import TEMPLATES
from autochess_tools.balance import DATA
from autochess_tools.balance.meta import MAX_UNITS, Stage
from autochess_tools.economy.model import Economy, Plan, Target, load, simulate

PATH = DATA / "budgets.json"
TURNS = (5, 8, 11, 14, 17, 20)
RESERVES = (0, 10, 20, 30)
"""存钱打法试的几档：手里留多少金币"""
WINDOW = 2
"""拟合一个回合档时用前后几个回合以内的阵容"""
CEILING = 520
"""取样的阵容最贵到多少（要盖过最后一个回合档的预算）"""


def sample(count: int, seed: int) -> list[Target]:
    """花费从低到高的随机阵容：每套先定一个上限，随机阵容超了就修到上限以内。"""
    from autochess_tools.balance.gold import GoldCards, GoldSpace

    cards, rng, found = GoldCards(TEMPLATES), random.Random(seed), {}
    for k in range(count):
        ceiling = 25 + (CEILING - 25) * k / max(1, count - 1)
        space = GoldSpace(cards, Stage("标定", 5, (), MAX_UNITS), rng, budget=ceiling)
        lineup = space.random_lineup()
        wants = space.wants(lineup)
        if wants is not None:
            found[wants, len(lineup)] = Target(wants, len(lineup))
    return list(found.values())


def measure(job: tuple[Economy, Target, int, int]) -> tuple[float, float]:
    """一套阵容的（期望花费, 凑齐的回合）。"""
    eco, goal, runs, seed = job
    plan, rng = Plan(eco, goal), random.Random(seed)
    rounds = [statistics.fmean(simulate(plan, rng, True, reserve).round for _ in range(runs)) for reserve in RESERVES]
    return plan.cost, min(rounds)


def main() -> None:
    parser = argparse.ArgumentParser(description="标定各回合的预算")
    parser.add_argument("--lineups", type=int, default=400)
    parser.add_argument("--runs", type=int, default=200, help="每套阵容每种打法模拟几次")
    parser.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2) // 2), help="默认一半核心")
    parser.add_argument("--seed", type=int, default=1)
    args = parser.parse_args()
    eco = load()
    goals = sample(args.lineups, args.seed)
    jobs = [(eco, goal, args.runs, args.seed + k) for k, goal in enumerate(goals)]
    with ProcessPoolExecutor(args.workers) as pool:
        points = np.array(list(pool.map(measure, jobs, chunksize=2)))
    cost, turn = points[:, 0], points[:, 1]
    budgets, errors = {}, []
    for t in TURNS:  # 每个回合档用它前后 WINDOW 回合以内的点拟合一条直线
        near = np.abs(turn - t) <= WINDOW
        line = np.polyfit(turn[near], cost[near], 1)
        errors.append(np.polyval(line, turn[near]) - cost[near])
        budgets[t] = int(round(float(np.polyval(line, t)) / 5) * 5)
    error = float(np.std(np.concatenate(errors)))
    inside = (turn >= TURNS[0] - WINDOW) & (turn <= TURNS[-1] + WINDOW)
    old = json.loads(PATH.read_text()) if PATH.exists() else {}
    PATH.write_text(json.dumps(budgets) + "\n")
    print(f"{len(goals)} 套阵容，其中 {int(inside.sum())} 套在第 {TURNS[0] - WINDOW}–{TURNS[-1] + WINDOW} 回合凑齐；")
    print(f"同样回合凑齐的阵容，花费相差约 ±{error:.0f} 金币（一个标准差）。\n")
    print("| 回合 | 预算 | 原来 |\n|---|---|---|")
    for t in TURNS:
        print(f"| {t} | {budgets[t]} | {old.get(str(t), '')} |")
    print(f"\n写到 {PATH}")


if __name__ == "__main__":
    main()
