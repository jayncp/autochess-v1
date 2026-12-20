"""按价值的预算搜阵容（docs/plans/archive/opponent-model.md 3.2，试验）：
价值不超过预算、人数不超过这一档的上阵人数的阵容里，互相克制后的均衡。
价值 = 角色的星级之和（觉醒的算 3 张）+ 装备的星级之和 × 装备的折算。
搜索的做法同按金币约束的搜索（gold.py），只换了合法的规则；每一档存一个文件，再跑会接着来。

用法（在 tools/ 下）：
  uv run --group balance python -m autochess_tools.balance.tiers run <预算> [--slots N] [--minutes N] [--threads N]
      [--fresh] [--out 目录]
"""

import argparse
import json
import os
import random
import signal
import sys
import time
from dataclasses import dataclass
from pathlib import Path

import numpy as np

from autochess_tools import data
from autochess_tools.awaken import TEMPLATES
from autochess_tools.balance import DATA
from autochess_tools.balance.gold import GoldCards, GoldMeta, GoldSpace, first_pool, read, restore, write
from autochess_tools.balance.meta import MAX_UNITS, Lineup, Stage, to_array

OUT = DATA / "runs" / "tiers"
EQUIP = 0.9
"""装备的折算"""
GRID = {
    (4, 1): [3, 4, 5, 6],
    (5, 2): [5, 6, 8, 10, 12, 14],
    (5, 3): [8, 10, 12, 14, 17, 20, 24, 28],
    (6, 4): [17, 20, 24, 28, 33, 38, 44, 50, 58],
    (7, 5): [28, 33, 38, 44, 50, 58, 66, 75, 85, 95, 105, 118],
}
"""档位：（上阵人数，能用的最高星级）是等级的参照（1 级；2 级；3、4 级；5、6 级；7 级），每种下面一串价值的预算。
同一个价值在不同等级下是不同的阵容：等级低的只能靠觉醒低星的牌凑价值。"""


@dataclass
class ValueSpace(GoldSpace):
    """价值不超过预算、人数不超过 slots 的阵容。"""

    slots: int = MAX_UNITS
    equip: float = EQUIP

    def value(self, lineup: Lineup) -> float:
        cards = self.cards
        total = 0.0
        for c, e in lineup:
            total += cards.star[c] * (3 if cards.awake(c) else 1)
            if e >= 0:
                total += cards.star[e] * self.equip
        return total

    def legal(self, lineup: Lineup) -> bool:
        if not 0 < len(lineup) <= self.slots or any(
            c not in self._allowed or e not in self._allowed for c, e in lineup
        ):
            return False
        return self.wants(lineup) is not None and self.value(lineup) <= self.budget + 1e-9

    def repair(self, lineup: Lineup, keep: int = -1) -> Lineup | None:
        rng = self.rng
        units = [
            (c if c in self._allowed else rng.choice(self.chars), e if e in self._allowed else -1)
            for c, e in lineup
            if c in self._allowed or c != keep
        ]
        while len(units) > self.slots:
            loose = [i for i, unit in enumerate(units) if keep not in unit]
            if not loose:
                return None
            del units[self.rng.choice(loose)]
        return super().repair(tuple(units), keep)

    def random_lineup(self, keep: int = -1) -> Lineup:
        rng = self.rng
        for _ in range(50):
            units = [(rng.choice(self.chars), -1) for _ in range(rng.randint(1, self.slots))]
            for i in rng.sample(range(len(units)), rng.randint(0, len(units))):
                units[i] = (units[i][0], rng.choice(self.equips))
            if keep >= 0:
                i = rng.randrange(len(units))
                units[i] = (keep, units[i][1]) if self.cards.kind[keep] == "character" else (units[i][0], keep)
            lineup = self.repair(tuple(units), keep)
            if lineup is not None and (keep < 0 or any(keep in unit for unit in lineup)):
                return lineup
        return self.alone(keep)


class ValueMeta(GoldMeta):
    space: ValueSpace  # ty: ignore[invalid-mutable-override]

    def climb(self, starts, keeps, steps, mutations):
        opponents, weights = self.opponents()
        return climb(self.space, starts, keeps, opponents, weights, steps, mutations)


def climb(space: ValueSpace, starts, keeps, opponents, weights, steps: int, mutations: int):
    """从每个起点爬山，找对 opponents（按 weights）得分最高的阵容；只用 space.chars、space.equips 里的牌。"""
    cards = space.cards
    twin = [t if k in space._allowed and t in space._allowed else -1 for k, t in enumerate(cards.twin)]
    cells, value = cards.engine.climb(
        to_array(starts),
        list(keeps),
        to_array(opponents),
        [float(w) for w in weights],
        steps,
        mutations,
        space.rng.getrandbits(63),
        space.chars,
        space.equips,
        cards.star,
        [],
        [],
        0,
        (space.prices, space.budget, cards.base, twin),
        (space.slots, space.equip),
    )
    units = np.asarray(cells).reshape(len(starts), MAX_UNITS, 2).tolist()
    found = [tuple((c, e) for c, e in lineup if c >= 0) for lineup in units]
    assert all(space.legal(x) for x in found), "Rust 和 Python 的阵容规则不一致"
    return found, np.array(value)


def space_for(budget: float, slots: int, star: int, seed: int, cards: GoldCards | None = None) -> ValueSpace:
    stage = Stage(f"价值 {budget:g}", star, (), MAX_UNITS)
    return ValueSpace(cards or GoldCards(TEMPLATES), stage, random.Random(seed), budget=budget, slots=slots)


def name(budget: float, slots: int, star: int) -> str:
    return f"{slots}-{star}-{budget:g}"


def restore_meta(space: ValueSpace, state: dict) -> ValueMeta:
    plain = restore(space, state)
    meta = ValueMeta(space)
    meta.pool, meta.payoff = plain.pool, plain.payoff
    return meta


def run(budget: float, slots: int, star: int, minutes: float, seed: int, fresh: bool, out: Path) -> None:
    path = out / f"{name(budget, slots, star)}.json"
    state = read(Path("/nonexistent") if fresh else path)
    space = space_for(budget, slots, star, seed + len(state["tops"]))
    stop = False

    def log(text: str) -> None:
        print(text, file=sys.stderr, flush=True)

    def halt(*_) -> None:
        nonlocal stop
        stop = True
        log("  收到中断，跑完这一轮就停")

    signal.signal(signal.SIGINT, halt)
    signal.signal(signal.SIGTERM, halt)
    start = time.time()
    if state["pool"]:
        meta = restore_meta(space, state)
        log(f"价值 {budget:g}（{slots} 人、最高 {star}★）：接着上次的 {len(meta.pool)} 套、{len(state['tops'])} 轮")
    else:
        meta = ValueMeta(space)
        legal = [x for x in first_pool(space) if space.legal(x)]
        meta.add(list(dict.fromkeys(legal + [space.random_lineup() for _ in range(300)])))
        log(f"价值 {budget:g}（{slots} 人、最高 {star}★）：从 {len(meta.pool)} 套起点开始")
    previous = None
    while not stop and time.time() - start < minutes * 60 and not state["done"]:
        began = time.time()
        top = meta.grow(1, log=lambda _: None)
        state["tops"].append(round(top, 4))
        state["seconds"] += time.time() - began
        # 均衡分布（库里的序号和权重）一起存，出表时不用重算整个库
        state["mix"] = [[int(i), round(float(x), 6)] for i, x in enumerate(meta.mix) if x > 1e-5]
        write(path, meta, state)
        log(f"  第 {len(state['tops'])} 轮：最强回应 {top:.3f}，库 {len(meta.pool)}，{time.time() - began:.0f} 秒")
        if top >= 0.52 or len(state["tops"]) < 4:
            continue
        began = time.time()
        forced = meta.forced(previous=previous, targets=space.targets())
        previous = {card: value for card, (value, _) in forced.items()}
        strong = [lineup for value, lineup in forced.values() if value >= 0.52]
        added = meta.add(strong)
        state["seconds"] += time.time() - began
        state["done"] = not added
        write(path, meta, state)
        log(f"  带卡搜索：{len(strong)} 套得分不低于 0.52，加入 {added} 套，{time.time() - began:.0f} 秒")
    log("搜索完成" if state["done"] else f"停在第 {len(state['tops'])} 轮，再跑会接着来")


def show(budget: float, slots: int, star: int, out: Path, top: int = 12) -> None:
    """打印一档的概况：轮数、收敛、均衡里权重最大的阵容。"""
    state = read(out / f"{name(budget, slots, star)}.json")
    if not state["pool"]:
        raise SystemExit("还没有这一档的存盘")
    space = space_for(budget, slots, star, 1)
    meta = restore_meta(space, state)
    meta.solve()
    lineups, weights = meta.opponents(mass=0.999, cap=3000)
    tops = state["tops"]
    print(
        f"价值 {budget:g}（{slots} 人、最高 {star}★）：{len(tops)} 轮、{state['seconds'] / 60:.0f} 分钟，"
        f"{'已完成' if state['done'] else '未完成'}；"
        f"最近 {'、'.join(f'{x:.3f}' for x in tops[-5:])}；库 {len(meta.pool)}，均衡里 {len(lineups)} 套"
        f"（折算 {1 / (weights**2).sum():.0f} 套）"
    )
    awake = sum(w * sum(space.cards.awake(c) for c, _ in x) for x, w in zip(lineups, weights, strict=True))
    size = sum(w * len(x) for x, w in zip(lineups, weights, strict=True))
    worth = sum(w * space.value(x) for x, w in zip(lineups, weights, strict=True))
    print(f"均衡里平均：价值 {worth:.1f}，{size:.1f} 人，觉醒 {awake:.1f} 张")
    for i in np.argsort(-weights)[:top]:
        x = lineups[i]
        print(f"- {weights[i]:.1%}　{space.value(x):.1f}　{space.cards.show(x)}")


def mixes(out: Path, mass: float = 0.99, cap: int = 400) -> list[dict]:
    """每一档存盘里的均衡分布：预算、人数、阵容（卡牌编号）和权重。几档共用一套卡牌编号。"""
    cards = GoldCards(TEMPLATES)
    found = []
    for path in sorted(out.glob("[0-9]-[0-9]-*.json"), key=lambda p: [float(x) for x in p.stem.split("-")]):
        slots, star, budget = (float(x) for x in path.stem.split("-"))
        state = read(path)
        space = space_for(budget, int(slots), int(star), 1, cards)
        if "mix" in state:
            index = {card: k for k, card in enumerate(cards.ids)}
            picked = sorted(state["mix"], key=lambda m: -m[1])[:cap]
            lineups = [tuple((index[c], index[e] if e else -1) for c, e in state["pool"][i]) for i, _ in picked]
            weights = np.array([x for _, x in picked])
            weights = weights / weights.sum()
        else:
            meta = restore_meta(space, state)
            meta.solve()
            lineups, weights = meta.opponents(mass=mass, cap=cap)
        found.append(
            {
                "budget": budget,
                "slots": int(slots),
                "star": int(star),
                "space": space,
                "lineups": lineups,
                "weights": weights,
                "rounds": len(state["tops"]),
                "done": state["done"],
                "tops": state["tops"][-3:],
            }
        )
    return found


def tables(out: Path) -> None:
    """各档之间的胜率（行对列，均衡分布对均衡分布）和每档的概况，写成 <目录>/tables.json，并打印。"""
    tiers = mixes(out)
    cards = tiers[0]["space"].cards
    n = len(tiers)
    win = np.zeros((n, n))
    for i, a in enumerate(tiers):
        for j, b in enumerate(tiers):
            score = np.asarray(cards.engine.cross(to_array(a["lineups"]), to_array(b["lineups"])))
            win[i, j] = a["weights"] @ score @ b["weights"]
    rows = []
    for tier in tiers:
        space, lineups, w = tier["space"], tier["lineups"], tier["weights"]
        rows.append(
            {
                "budget": tier["budget"],
                "slots": tier["slots"],
                "star": tier["star"],
                "rounds": tier["rounds"],
                "done": tier["done"],
                "value": float(sum(x * space.value(one) for one, x in zip(lineups, w, strict=True))),
                "units": float(sum(x * len(one) for one, x in zip(lineups, w, strict=True))),
                "awake": float(sum(x * sum(cards.awake(c) for c, _ in one) for one, x in zip(lineups, w, strict=True))),
                "cost": float(sum(x * GoldSpace.cost(space, one) for one, x in zip(lineups, w, strict=True))),
                "lineups": len(lineups),
            }
        )
    (out / "tables.json").write_text(json.dumps({"tiers": rows, "win": win.round(4).tolist()}, ensure_ascii=False))
    print("人数 星 预算 | 轮数 完成 | 均衡里：套数 价值 人数 觉醒 期望花费")
    for r in rows:
        print(
            f"{r['slots']} {r['star']} {r['budget']:5g} | {r['rounds']:3d} {'是' if r['done'] else '否'} | "
            f"{r['lineups']:4d} {r['value']:6.1f} {r['units']:4.1f} {r['awake']:4.1f} {r['cost']:7.1f}"
        )
    print("\n胜率（行对列，%）")
    print("        " + " ".join(f"{t['budget']:4g}" for t in tiers))
    for i, tier in enumerate(tiers):
        print(
            f"{tier['slots']}{tier['star']} {tier['budget']:4g} "
            + " ".join(f"{round(win[i, j] * 100):4d}" for j in range(n))
        )


LEVEL = {(4, 1): 1, (5, 2): 2, (5, 3): 3, (5, 4): 4, (6, 4): 5, (6, 5): 6, (7, 5): 7}
"""每种档位按哪一级的商店概率抽牌（校准用）"""
SHOPS = [1, 2, 4, 8, 16, 32, 64]
"""看过几次商店"""


def calib(out: Path, trials: int, seed: int, full: bool, only: str = "") -> None:
    """配合的校准：只能用"看过 n 次商店里出现过的牌"（出现 3 次以上的角色可以觉醒）时，
    这一档价值下最强的阵容对这一档均衡分布的得分。写成 <目录>/calib.json，并打印。
    玩家手里的牌是商店给的，凑不出搜出来的那些阵容；这张表是"价值 × 配合的程度"里配合的那一半。
    full：只量"所有的牌都能用"的一列（记成看过 0 次），写成 calib-full.json。同样的搜法在牌都能用时
    也不一定找得到 0.5 分的阵容（大的档搜得不够），用的时候拿它当分母。
    only：只量这几档（"人数-星级-预算"，逗号隔开），文件名后面带上第一档的名字，几个进程可以同时跑。"""
    shops = [0] if full else SHOPS
    odds = json.loads((DATA.parents[1] / "data" / "economy.json").read_text())["odds"]
    tiers = mixes(out)
    cards = tiers[0]["space"].cards
    if only:
        tiers = [t for t in tiers if name(t["budget"], t["slots"], t["star"]) in only.split(",")]
    rng = random.Random(seed)
    rows = []
    print("人数 星 预算 | 看过 " + " ".join(f"{n:5d}" for n in shops) + " 次商店：得分（括号里是用掉的价值）")
    for tier in tiers:
        space: ValueSpace = tier["space"]
        chars = {k: [c for c in space.chars if cards.star[c] == k and not cards.awake(c)] for k in range(1, 6)}
        equips = {k: [e for e in space.equips if cards.star[e] == k] for k in range(1, 6)}
        level = LEVEL.get((tier["slots"], tier["star"]), 7)
        stars = [k for k in range(1, tier["star"] + 1) if odds[level - 1][k - 1] > 0]
        weights = [odds[level - 1][k - 1] for k in stars]
        every = (space.chars, space.equips, space._allowed)
        row = {"slots": tier["slots"], "star": tier["star"], "budget": tier["budget"], "score": [], "value": []}
        for n in shops:
            scores, values = [], []
            for _ in range(trials):
                seen: dict[int, int] = {}
                for k in rng.choices(stars, weights, k=n * 4):
                    c = rng.choice(chars[k])
                    seen[c] = seen.get(c, 0) + 1
                have = [rng.choice(equips[k]) for k in rng.choices(stars, weights, k=n * 2)]
                if full:
                    space.chars, space.equips, space._allowed = every
                else:
                    space.chars = sorted(seen) + sorted(cards.twin[c] for c, count in seen.items() if count >= 3)
                    space.equips = sorted(set(have))
                    space._allowed = set(space.chars) | set(space.equips) | {-1}
                starts = []
                for _ in range(200):
                    units, left = [], space.budget
                    for c in rng.sample(space.chars, min(len(space.chars), space.slots)):
                        worth = cards.star[c] * (3 if cards.awake(c) else 1)
                        if worth > left:
                            continue
                        left -= worth
                        e = rng.choice(space.equips)
                        if rng.random() < 0.5 and cards.star[e] * space.equip <= left:
                            left -= cards.star[e] * space.equip
                            units.append((c, e))
                        else:
                            units.append((c, -1))
                    if units and space.legal(tuple(units)):
                        starts.append(tuple(units))
                    if len(starts) == 16:
                        break
                if not starts:
                    scores.append(0.0)
                    values.append(0.0)
                    continue
                found, value = climb(space, starts, [-1] * len(starts), tier["lineups"], tier["weights"], 25, 24)
                best = int(np.argmax(value))
                scores.append(float(value[best]))
                values.append(space.value(found[best]))
            row["score"].append(round(float(np.mean(scores)), 4))
            row["value"].append(round(float(np.mean(values)), 2))
        space.chars, space.equips, space._allowed = every
        rows.append(row)
        cells = " ".join(f"{x * 100:3.0f}({v:3.0f})" for x, v in zip(row["score"], row["value"], strict=True))
        print(f"{row['slots']} {row['star']} {row['budget']:5g} | {cells}", flush=True)
    file = ("calib-full" if full else "calib") + (f".{only.split(',')[0]}" if only else "") + ".json"
    (out / file).write_text(json.dumps({"shops": shops, "tiers": rows}, ensure_ascii=False))


OLD = [0, 4, 16, 64]
"""以前的等级看过几次商店"""
NOW = [1, 4, 16, 64]
"""现在的等级看过几次商店"""
CHANGES = 3
"""看到对手之后变阵，最多从主力阵容改几步"""


def respond(out: Path, trials: int, foes: int, seed: int, only: str) -> None:
    """对着具体的对手摆阵：玩家的牌池是一路上看过的商店里出现过的牌（以前的等级 OLD 次、现在的等级 NOW 次，
    出现 3 次以上的角色可以觉醒）。先摆一套不知道对手是谁时最好的主力阵容（blind，对手被遮住时）；
    看到对手之后从主力阵容出发改几步（换位置、换上手里的牌），每个对手各找最好的，取平均（seen）。
    对手从这一档的均衡分布里抽。写成 <目录>/respond.<档>.json。
    玩家能用的星级按这一级的商店概率，可以比这一档对手的最高星级高。"""
    odds = json.loads((DATA.parents[1] / "data" / "economy.json").read_text())["odds"]
    tier = next(t for t in mixes(out) if name(t["budget"], t["slots"], t["star"]) == only)
    cards = tier["space"].cards
    rng = random.Random(seed)
    level = LEVEL[(tier["slots"], tier["star"])]
    top = max(k for k in range(1, 6) if odds[level - 1][k - 1] > 0)
    space = space_for(tier["budget"], tier["slots"], top, seed, cards)
    chars = {k: [c for c in space.chars if cards.star[c] == k and not cards.awake(c)] for k in range(1, 6)}
    equips = {k: [e for e in space.equips if cards.star[e] == k] for k in range(1, 6)}

    def draw(seen: dict[int, int], have: set[int], at: int, shops: int) -> None:
        stars = [k for k in range(1, 6) if odds[at - 1][k - 1] > 0]
        weights = [odds[at - 1][k - 1] for k in stars]
        for k in rng.choices(stars, weights, k=shops * 4):
            c = rng.choice(chars[k])
            seen[c] = seen.get(c, 0) + 1
        have.update(rng.choice(equips[k]) for k in rng.choices(stars, weights, k=shops * 2))

    def starts() -> list[Lineup]:
        found = []
        for _ in range(200):
            units, left = [], space.budget
            for c in rng.sample(space.chars, min(len(space.chars), space.slots)):
                worth = cards.star[c] * (3 if cards.awake(c) else 1)
                if worth > left:
                    continue
                left -= worth
                e = rng.choice(space.equips) if space.equips else -1
                if e >= 0 and rng.random() < 0.5 and cards.star[e] * space.equip <= left:
                    left -= cards.star[e] * space.equip
                    units.append((c, e))
                else:
                    units.append((c, -1))
            if units and space.legal(tuple(units)):
                found.append(tuple(units))
            if len(found) == 12:
                break
        return found

    every = (space.chars, space.equips, space._allowed)
    cells = [(a, b) for a in OLD for b in NOW] + [(-1, -1)]  # 最后一格：所有的牌都能用
    table = {"seen": [], "blind": [], "made": []}
    for old, now in cells:
        seen_scores, blind_scores = [], []
        made = np.zeros(12)  # 主力阵容里：普通的 1–5★ 各几张、觉醒的 1–5★ 各几张、以前的等级就见过的牌几张、一共几张
        early: set[int] = set()
        if old > 0 and level == 1:
            table["seen"].append(None)
            table["blind"].append(None)
            table["made"].append(None)
            continue
        for _ in range(trials):
            if old < 0:
                space.chars, space.equips, space._allowed = every
            else:
                seen: dict[int, int] = {}
                have: set[int] = set()
                below = [max(1, level - 1), max(1, level - 2)]
                draw(seen, have, below[0], old - old // 2)
                draw(seen, have, below[1], old // 2)
                early = set(seen)
                draw(seen, have, level, now)
                space.chars = sorted(seen) + sorted(cards.twin[c] for c, count in seen.items() if count >= 3)
                space.equips = sorted(have)
                space._allowed = set(space.chars) | set(space.equips) | {-1}
            begin = starts()
            # 再拿这一档均衡里的阵容当起点：换掉牌池里没有的牌（大的档从随机的起点爬不到好阵容）
            for i in rng.choices(range(len(tier["lineups"])), [float(w) for w in tier["weights"]], k=24):
                fixed = space.repair(tier["lineups"][i])
                if fixed is not None and space.legal(fixed):
                    begin.append(fixed)
            begin = list(dict.fromkeys(begin))
            picked = rng.choices(range(len(tier["lineups"])), [float(w) for w in tier["weights"]], k=foes)
            rivals = [tier["lineups"][i] for i in picked]
            if not begin:
                seen_scores.append(0.0)
                blind_scores.append(0.0)
                continue
            # 主力阵容：不知道对手是谁时最好的一套（对这一档均衡里抽的 64 套爬，再按整个均衡分布挑）
            sample = rng.choices(range(len(tier["lineups"])), [float(w) for w in tier["weights"]], k=64)
            meta = [tier["lineups"][i] for i in sample]
            found, _ = climb(space, begin, [-1] * len(begin), meta, [1 / 64] * 64, 25, 24)
            found = list(dict.fromkeys(found))
            wide = np.asarray(cards.engine.cross(to_array(found), to_array(tier["lineups"]))) @ tier["weights"]
            main = found[int(wide.argmax())]
            for c, _ in main:
                made[cards.star[c] - 1 + (5 if cards.awake(c) else 0)] += 1 / trials
                made[10] += (cards.base[c] in early) / trials
                made[11] += 1 / trials
            blind_scores.append(float(wide.max()))
            # 看到对手之后变阵：从主力阵容出发最多改 CHANGES 步（换位置、换上手里的牌），每个对手各找一遍
            candidates = [main]
            for i in range(foes):
                weights = [0.6 if j == i else 0.4 / max(1, foes - 1) for j in range(foes)]
                near, _ = climb(space, [main] * 6, [-1] * 6, rivals, weights, CHANGES, 24)
                candidates += near
            candidates = list(dict.fromkeys(candidates))
            score = np.asarray(cards.engine.cross(to_array(candidates), to_array(rivals)))
            seen_scores.append(float(score.max(axis=0).mean()))
        table["made"].append([round(float(x), 2) for x in made])
        table["seen"].append(round(float(np.mean(seen_scores)), 4))
        table["blind"].append(round(float(np.mean(blind_scores)), 4))
        print(
            f"{only} 以前 {old:3d} 现在 {now:3d}：看得到 {table['seen'][-1]:.3f}，遮住 {table['blind'][-1]:.3f}",
            flush=True,
        )
    space.chars, space.equips, space._allowed = every
    row = {
        "slots": tier["slots"],
        "star": tier["star"],
        "budget": tier["budget"],
        "level": level,
        "old": OLD,
        "now": NOW,
        **table,
    }
    (out / f"respond.{only}.json").write_text(json.dumps(row, ensure_ascii=False))


def wealth(out: Path, seed: int) -> None:
    """财富的兑换：每一档里，必须带某一张财富牌的最强阵容，对这一档均衡分布的得分和平均每场拿的金币
    （不带的是 0.5 上下、0 金币）。对手不带财富牌。写成 <目录>/wealth.json，并打印。"""
    tiers = mixes(out)
    cards = GoldCards(TEMPLATES, economy=True)
    assert cards.ids == tiers[0]["space"].cards.ids
    coins = [k for k, card in enumerate(cards.ids) if cards.base[k] == k and data.economy(card)]
    rows = []
    print("人数 星 预算 | 每张财富牌：得分 / 每场金币")
    for tier in tiers:
        space = space_for(tier["budget"], tier["slots"], tier["star"], seed, cards)
        usable = [k for k in coins if k in space._allowed and space.legal(space.alone(k))]
        starts = [space.random_lineup(k) for k in usable for _ in range(8)]
        keeps = [k for k in usable for _ in range(8)]
        row = {"slots": tier["slots"], "star": tier["star"], "budget": tier["budget"], "cards": {}}
        if starts:
            found, value = climb(space, starts, keeps, tier["lineups"], tier["weights"], 30, 24)
            gold = np.asarray(cards.engine.wealth(to_array(found), to_array(tier["lineups"]))) @ tier["weights"]
            for i, k in enumerate(usable):
                best = i * 8 + int(np.argmax(value[i * 8 : i * 8 + 8]))
                row["cards"][cards.ids[k]] = [round(float(value[best]), 4), round(float(gold[best]), 2)]
        rows.append(row)
        cells = "　".join(f"{data.name(c)} {x * 100:.0f}/{g:.1f}" for c, (x, g) in row["cards"].items())
        print(f"{row['slots']} {row['star']} {row['budget']:5g} | {cells}", flush=True)
    (out / "wealth.json").write_text(json.dumps({"tiers": rows}, ensure_ascii=False))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["run", "show", "tables", "calib", "respond", "wealth"])
    parser.add_argument("budget", type=float, nargs="?", default=0.0, help="价值的预算（tables 不用）")
    parser.add_argument("--slots", type=int, default=7, help="上阵人数的上限")
    parser.add_argument("--star", type=int, default=5, help="能用的最高星级")
    parser.add_argument("--minutes", type=float, default=30)
    parser.add_argument("--threads", type=int, default=max(1, (os.cpu_count() or 2) // 2), help="默认一半核心")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--full", action="store_true", help="calib 只量所有的牌都能用的一列")
    parser.add_argument("--trials", type=int, default=24, help="calib 每格抽几次")
    parser.add_argument("--foes", type=int, default=8, help="respond 每次抽几个对手")
    parser.add_argument("--only", default="", help="calib 只量这几档（人数-星级-预算，逗号隔开）")
    parser.add_argument("--fresh", action="store_true")
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args()
    os.environ["RAYON_NUM_THREADS"] = str(args.threads)
    if args.command == "tables":
        tables(args.out)
        return
    if args.command == "wealth":
        wealth(args.out, args.seed)
        return
    if args.command == "respond":
        respond(args.out, args.trials, args.foes, args.seed, args.only)
        return
    if args.command == "calib":
        calib(args.out, args.trials, args.seed, args.full, args.only)
        return
    if args.command == "show":
        show(args.budget, args.slots, args.star, args.out)
        return
    run(args.budget, args.slots, args.star, args.minutes, args.seed, args.fresh, args.out)


if __name__ == "__main__":
    main()
