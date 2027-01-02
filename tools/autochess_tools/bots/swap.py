"""同星级的牌互相顶替：真对局的阵容里拿掉一张，换成同星级的别的牌、放在最合适的位置，胜率多少。看一张牌在同伴里排第几。

用法：uv run python -m autochess_tools.bots.swap <名字> <回合从> <到> <牌> [牌 …] [--try 牌:项=值,… …]
--try 造一张改了数的（如 ninja:strength=10、kunai:strength=6、phantom_blade:strength=14,rally=4），和同伴一起比。
对手是同一段回合里别的座位的真阵容。排名是平均胜率的；"最合适"是几成阵容里它是同星级里最好的那张。
"""

import json
import os
import sys
from typing import Any

import numpy as np

from autochess_tools.bots.report import AWAKENED, CARDS, load
from autochess_tools.data import REPO, name

os.environ.setdefault("RAYON_NUM_THREADS", "6")
from autochess_engine import Engine  # noqa: E402

LINEUPS, FOES = 260, 240
type Lineup = list[list[str]]


def variant(text: str) -> dict[str, Any]:
    card_id, _, changes = text.partition(":")
    out = json.loads(json.dumps(CARDS[card_id]))
    for pair in changes.split(","):
        key, value = pair.split("=")
        if key == "strength":
            out[key] = int(value)
        else:
            out.setdefault("skills_1", {})[key] = int(value)
    return out | {"id": text, "no": 9000 + len(CARDS) % 7}


def options(lineup: Lineup, at: int, card: str) -> list[Lineup]:
    """角色：接过原来那位的装备，站哪一位都试；装备：给谁都试，原来戴着的换给空出来的那位。"""
    out = []
    if CARDS[card.split(":")[0]]["type"] == "character":
        rest = [list(u) for i, u in enumerate(lineup) if i != at]
        for k in range(len(lineup)):
            out.append([*rest[:k], [card, lineup[at][1]], *rest[k:]])
    else:
        for k in range(len(lineup)):
            trial = [list(u) for u in lineup]
            trial[at][1], trial[k][1] = trial[k][1], card
            if k == at:
                trial[at][1] = card
            out.append(trial)
    return out


def main() -> None:
    args = sys.argv[1:]
    cut = args.index("--try") if "--try" in args else len(args)
    run, first, last, *cards = args[:cut]
    tries = [variant(t) for t in args[cut + 1 :]]
    extra = json.loads((REPO / "data" / "awakened.json").read_text(encoding="utf-8")) + tries
    engine = Engine(str(REPO / "data" / "cards.json"), json.dumps(extra))
    index = {c: i for i, c in enumerate(engine.ids())}
    rows = [r for r in load(run) if r["t"] == "turn" and int(first) <= r["turn"] <= int(last) and r["lineup"]]
    rows = [r for r in rows if all(c == "" or c in index for u in r["lineup"] for c in u)]
    rng = np.random.default_rng(3)

    def encode(lineups: list[Lineup]) -> np.ndarray:
        out = np.full((len(lineups), 7, 2), -1, np.int32)
        for i, lineup in enumerate(lineups):
            for k, (unit, equip) in enumerate(lineup):
                out[i, k] = index[unit], index.get(equip, -1)
        return out

    foes = encode([rows[i]["lineup"] for i in rng.choice(len(rows), FOES, replace=False)])
    for card in cards:
        kind, star = CARDS[card]["type"], CARDS[card]["star"]
        peers = [
            c
            for c, v in CARDS.items()
            if v["type"] == kind and v["star"] == star and v.get("special_skills", {}) is not None
        ]
        peers += [
            t["id"]
            for t in tries
            if CARDS[t["id"].split(":")[0]]["type"] == kind and CARDS[t["id"].split(":")[0]]["star"] == star
        ]
        spots = [
            (r["lineup"], k)
            for i in rng.permutation(len(rows))
            for r in [rows[i]]
            for k in rng.permutation(len(r["lineup"]))[:7]
            if r["lineup"][k][0 if kind == "character" else 1] in CARDS
            and CARDS[r["lineup"][k][0 if kind == "character" else 1]]["star"] == star
            and not r["lineup"][k][0].endswith(AWAKENED)
        ][:LINEUPS]
        table = np.zeros((len(spots), len(peers)))
        for j, peer in enumerate(peers):
            trials = [options(lineup, at, peer) for lineup, at in spots]
            wins = engine.cross(np.ascontiguousarray(encode([x for t in trials for x in t])), foes).mean(1)
            edges = np.cumsum([0, *map(len, trials)])
            table[:, j] = [wins[a:b].max() for a, b in zip(edges, edges[1:], strict=False)]
        real = [j for j, p in enumerate(peers) if ":" not in p]
        best = table[:, real].max(1)
        means = table.mean(0)
        order = sorted(real, key=lambda j: -means[j])
        typical = np.median(means[real])
        label = "角色" if kind == "character" else "装备"
        print(f"\n{run} 第 {first}–{last} 回合，{star}★{label}，{len(spots)} 处，同伴的中位 {typical:.3f}")
        print("  前几名：" + "、".join(f"{name(peers[j])} {means[j] - typical:+.3f}" for j in order[:8]))
        print("  末几名：" + "、".join(f"{name(peers[j])} {means[j] - typical:+.3f}" for j in order[-5:]))
        for j, peer in enumerate(peers):
            if peer in cards or ":" in peer:
                place = sum(means[k] > means[j] for k in real) + 1
                first_ = np.mean(table[:, j] >= best - 1e-9)
                spread = (table[:, j] - np.median(table[:, real], axis=1)).std() / len(spots) ** 0.5
                shown = name(peer) if ":" not in peer else peer
                print(
                    f"  {shown:<34} {means[j] - typical:+.3f} ±{2 * spread:.3f}"
                    f"  第 {place}/{len(real)}  最合适 {first_:.0%}"
                )


if __name__ == "__main__":
    main()
