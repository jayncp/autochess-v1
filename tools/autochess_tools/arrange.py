"""找摆法：给敌方的阵容和我方的牌，把我方所有不同的摆法都打一遍，看能赢的占多少、是哪些。出题和学摆位用。

口径（同 docs/design/levels.md）：敌方是 P1、顺序不变，我方是 P2；只有赢算赢，平局单列；相同的卡互换算同一种摆法。
- 默认：我方的角色、装备全都上，只换顺序、换装备装在谁身上（一个角色最多一件）。
- --slots N：最多上 N 个角色，角色可以不全上、装备可以不用（闯关的口径）。

阵容码的写法见 docs/design/lineup-code.md（卡名或英文 id，觉醒牌加 *）。我方只是列出有哪些牌，顺序和搭配无所谓；
装备比角色多时，多出来的写成单独一个位置、前面加 +（"老虎+铁剑 / 士兵 / +狮心"）。

用法：
  just arrange "<敌方阵容码>" "<我方的牌>" [--slots N] [--limit 50] [--threads N]
"""

import argparse
import json
import os
import re
from collections import Counter
from collections.abc import Iterator
from functools import cache
from itertools import combinations, permutations

import numpy as np

from autochess_tools import data
from autochess_tools.sim import engine

SLOTS = 7
BATCH = 200_000
type Pair = tuple[int, int]
"""一个位置：（角色编号, 装备编号或 -1）"""


class Cards:
    """正式卡、觉醒牌、衍生卡：名字和编号互查。"""

    def __init__(self) -> None:
        files = [data.REPO / "data" / f"{name}.json" for name in ("awakened", "derived")]
        extra = [c for file in files for c in json.loads(file.read_text())]
        self.engine = engine(extra)
        self.ids = self.engine.ids()
        self.kind = {c["id"]: c["type"] for c in [*data.cards().values(), *extra]}
        self.by_name = {data.name(i): i for i in self.ids} | {i: i for i in self.ids}

    def find(self, text: str, kind: str) -> int:
        name = re.sub(r"\s*\*$", "", text.strip())
        card = self.by_name.get(name, "")
        if card and name != text.strip() and not card.endswith("_awakened"):
            card = f"{card}_awakened"
        if self.kind.get(card) != kind:
            raise SystemExit(f"认不出的{'角色' if kind == 'character' else '装备'}：{text.strip()}")
        return self.engine.index(card)

    def name(self, card: int) -> str:
        base = self.ids[card].removesuffix("_awakened")
        return data.name(base) + ("*" if base != self.ids[card] else "")

    def parse(self, code: str) -> tuple[list[int], list[int]]:
        """阵容码 → （角色, 装备）；角色按写的顺序，没带装备的位置装备是 -1，单独的装备（+装备）角色是 -1。"""
        text = code.translate(str.maketrans("＋／＊　 ", "+/*  "))
        chars, equips = [], []
        for spot in filter(None, (s.strip() for s in re.split(r"[/\n]", text))):
            first, _, second = spot.partition("+")
            chars.append(self.find(first, "character") if first.strip() else -1)
            equips.append(self.find(second, "equipment") if second.strip() else -1)
        return chars, equips

    def code(self, lineup: list[Pair]) -> str:
        return " / ".join(self.name(c) + (f"+{self.name(e)}" if e >= 0 else "") for c, e in lineup)


@cache
def orders(labels: tuple[int, ...]) -> np.ndarray:
    """一组位置（相同的牌标成同一个数）所有不同的排列，每行是下标。"""
    rows = np.array(list(permutations(range(len(labels)))), dtype=np.int8)
    _, first = np.unique(np.array(labels)[rows], axis=0, return_index=True)
    return rows[np.sort(first)]


def boards(chars: list[int], equips: list[int], slots: int | None) -> Iterator[tuple[Pair, ...]]:
    """场上有哪些（角色, 装备）的组合（不管顺序，不重复）。slots 是 None：全都上。"""
    sizes = [len(chars)] if slots is None else range(1, min(slots, len(chars)) + 1)
    seen = set()
    for n in sizes:
        for team in sorted(set(combinations(sorted(chars), n))):
            gear_sizes = [len(equips)] if slots is None else range(min(n, len(equips)) + 1)
            for k in gear_sizes:
                for gear in sorted(set(combinations(sorted(equips), k))):
                    for worn in set(permutations(gear + (-1,) * (n - k))):
                        board = tuple(sorted(zip(team, worn, strict=True)))
                        if board not in seen:
                            seen.add(board)
                            yield board


def lineups(board: tuple[Pair, ...]) -> np.ndarray:
    """一个组合所有不同的摆法：(几种, 7, 2)，后面的空位是 -1。"""
    labels = {pair: i for i, pair in enumerate(dict.fromkeys(board))}
    rows = orders(tuple(labels[pair] for pair in board))
    out = np.full((len(rows), SLOTS, 2), -1, dtype=np.int32)
    out[:, : len(board)] = np.array(board, dtype=np.int32)[rows]
    return out


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("enemy", help="敌方的阵容码（顺序不变）")
    parser.add_argument("mine", help="我方的牌（阵容码的写法）")
    parser.add_argument("--slots", type=int, help="最多上几个角色；给了就可以不全上、装备可以不用")
    parser.add_argument("--limit", type=int, default=50, help="最多列出多少种能赢的摆法")
    parser.add_argument("--threads", type=int, default=max(1, (os.cpu_count() or 2) // 2), help="默认一半核心")
    args = parser.parse_args()

    cards = Cards()
    foe_chars, foe_equips = cards.parse(args.enemy)
    if not foe_chars or -1 in foe_chars or len(foe_chars) > SLOTS:
        raise SystemExit("敌方的阵容码要有 1–7 个角色，装备都装在角色身上")
    foe = np.full((1, SLOTS, 2), -1, dtype=np.int32)
    foe[0, : len(foe_chars)] = list(zip(foe_chars, foe_equips, strict=True))
    chars, equips = cards.parse(args.mine)
    chars, equips = [c for c in chars if c >= 0], [e for e in equips if e >= 0]
    if not chars:
        raise SystemExit("我方没有角色")
    if args.slots is None and (len(chars) > SLOTS or len(equips) > len(chars)):
        raise SystemExit("我方的角色多于 7 个，或者装备比角色多：全都上摆不下，用 --slots N 限制人数")
    if args.slots is not None and not 1 <= args.slots <= SLOTS:
        raise SystemExit("--slots 是 1–7")

    counts = Counter()  # 胜、平、负
    lead, size = Counter(), Counter()  # 能赢的摆法：打头的角色、上了几个角色
    best: list[tuple[int, list[Pair]]] = []  # 能赢的：（我方剩的战斗力, 摆法）
    close: list[tuple[int, list[Pair]]] = []  # 没赢的里敌方剩得最少的：（敌方剩的战斗力, 摆法）

    def fight(batch: list[np.ndarray]) -> None:
        mine = np.concatenate(batch)
        winner, _, left, kept = cards.engine.simulate_ids(np.repeat(foe, len(mine), axis=0), mine, args.threads)
        won = winner == 2
        counts.update({"win": int(won.sum()), "draw": int((winner == 3).sum()), "lose": int((winner == 1).sum())})
        lead.update(Counter(mine[won, 0, 0].tolist()))
        size.update(Counter((mine[won, :, 0] >= 0).sum(axis=1).tolist()))
        ranked = ((np.flatnonzero(won), -kept.sum(axis=1), best), (np.flatnonzero(~won), left.sum(axis=1), close))
        for rows, score, keep in ranked:
            top = rows[np.argsort(score[rows], kind="stable")[: args.limit]]
            keep += [(int(score[i]), [(int(c), int(e)) for c, e in mine[i] if c >= 0]) for i in top]
            keep.sort(key=lambda x: x[0])
            del keep[args.limit :]

    batch, rows = [], 0
    for board in boards(chars, equips, args.slots):
        batch.append(lineups(board))
        rows += len(batch[-1])
        if rows >= BATCH:
            fight(batch)
            batch, rows = [], 0
    if batch:
        fight(batch)

    total = sum(counts.values())
    print(f"敌方：{cards.code(list(zip(foe_chars, foe_equips, strict=True)))}")
    mine = "；".join(
        f"{label} {'、'.join(cards.name(c) for c in items) or '无'}"
        for label, items in (("角色", chars), ("装备", equips))
    )
    rule = "全都上" if args.slots is None else f"最多上 {args.slots} 个角色，装备可以不用"
    print(f"我方：{mine}（{rule}）")
    win, draw, lose = counts["win"], counts["draw"], counts["lose"]
    print(f"{total} 种摆法：赢 {win}（{win / total:.2%}），平 {draw}，输 {lose}")
    if not best:
        print("没有能赢的摆法。敌方剩得最少的几种（敌方剩的战斗力）：")
        for score, lineup in close[:5]:
            print(f"  {score:4d}  {cards.code(lineup)}")
        return
    print("能赢的摆法按打头的角色：" + "，".join(f"{cards.name(c)} {n}" for c, n in lead.most_common()))
    if args.slots is not None:
        print("按上了几个角色：" + "，".join(f"{n} 个 {size[n]}" for n in sorted(size)))
    print(f"能赢的摆法（按我方剩的战斗力，列 {len(best)} / {counts['win']} 种）：")
    for score, lineup in best:
        print(f"  {-score:4d}  {cards.code(lineup)}")


if __name__ == "__main__":
    main()
