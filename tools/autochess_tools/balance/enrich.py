"""给冒险的对手池加阵容（docs/plans/archive/opponent-model.md 3.3），让玩家少见到重复的、
各种体系和种族都遇得到。三个来源：

- runs：模拟的对局里机器人上场的阵容（凑出来的）；
- vary：拿池里的阵容换一件装备、换一张同星级的角色、调顺序（凑出来的）；
- theme：按主题搜。5 个种族（角色全是这一族）和 7 个体系（腐蚀、盾、狂暴、集结、振奋支援、协战、致命：
  带这类词条的牌占多数），在第一层的每一档里只用这个主题的牌，找对这一档的均衡分布得分高的阵容（均衡的那一类）。

找到的先写成一份"候选"（阵容和来源），几个进程可以同时做；add 给候选量强度分、并进对手池，再按来源和强度分的格子削薄
（每格留几套），池不会越加越大。来源记在池的 source 里（原有的是 meta、run）。

用法（在 tools/ 下，要第一层各档的存盘 balance/runs/tiers/）：
  uv run --group balance python -m autochess_tools.balance.enrich runs 对局.jsonl … --out 候选.json
  uv run --group balance python -m autochess_tools.balance.enrich vary --count 20000 --out 候选.json
  uv run --group balance python -m autochess_tools.balance.enrich theme [--only 主题,…] --out 候选.json
  uv run --group balance python -m autochess_tools.balance.enrich add 候选.json … [--keep 8]
  uv run --group balance python -m autochess_tools.balance.enrich shift 各来源好打多少.json
  uv run --group balance python -m autochess_tools.balance.enrich show
"""

import argparse
import json
import random
from collections import Counter
from pathlib import Path

import numpy as np

from autochess_tools.balance.lobby import RARE, SYSTEMS
from autochess_tools.balance.meta import Lineup
from autochess_tools.balance.tiers import OUT, ValueSpace, climb, mixes, space_for
from autochess_tools.balance.trial import ADVENTURE, Ruler, worth

RACES = ("beast", "human", "elf", "divine", "nature")
THEMES = (*RACES, *SYSTEMS)
BUCKET = 0.1
"""削薄时强度分的格子有多宽"""


def tags(cards) -> list[frozenset[str]]:
    """各卡属于哪些体系（觉醒版同原卡），同整局模拟的分法。"""
    found = []
    for k in range(len(cards.ids)):
        text = json.dumps(cards.cards[cards.ids[cards.base[k]]])
        found.append(frozenset(name for name, words in SYSTEMS.items() if any(f'"{w}"' in text for w in words)))
    return found


def system(lineup: Lineup, tag: list[frozenset[str]]) -> str:
    """一套阵容的体系：带这类词条的牌最多的那一类，至少 3 张（协战、致命 2 张就算）；都不够是混搭。"""
    count: Counter[str] = Counter(t for unit in lineup for k in unit if k >= 0 for t in tag[k])
    for name, least in RARE.items():
        if count[name] >= least:
            return name
    best = max((name for name in SYSTEMS if name not in RARE), key=lambda name: count[name])
    return best if count[best] >= 3 else "混搭"


def races(cards, k: int) -> list[str]:
    return cards.cards[cards.ids[cards.base[k]]].get("races", [])


def from_runs(args: argparse.Namespace) -> list[tuple[Lineup, str]]:
    """对局里上场的阵容：每个回合最多 cap 套不一样的。"""
    rng = random.Random(args.seed)
    rounds: dict[int, set[Lineup]] = {}
    for path in args.files:
        with path.open() as file:
            for line in file:
                for x in json.loads(line)["log"]:
                    if x["lineup"]:
                        rounds.setdefault(x["round"], set()).add(tuple(tuple(u) for u in x["lineup"]))
    found = []
    for r in sorted(rounds):
        some = sorted(rounds[r])
        found += [(x, "run") for x in rng.sample(some, min(len(some), args.cap))]
    return found


def vary(args: argparse.Namespace) -> list[tuple[Lineup, str]]:
    """池里的阵容改一两处：换装备、给没带的角色加一件、换一张同星级同形态的角色、调顺序。"""
    rng = random.Random(args.seed)
    pool = json.loads(args.pool.read_text())
    space = space_for(999, 7, 5, args.seed)
    cards = space.cards
    chars: dict[tuple[int, bool], list[int]] = {}
    for c in space.chars:
        chars.setdefault((cards.star[c], cards.awake(c)), []).append(c)
    equips: dict[int, list[int]] = {}
    for e in space.equips:
        equips.setdefault(cards.star[e], []).append(e)
    found: set[Lineup] = set()
    base = [tuple(tuple(u) for u in x) for x in pool["lineups"]]
    for _ in range(args.count * 20):
        if len(found) >= args.count:
            break
        units = [list(u) for u in rng.choice(base)]
        for _ in range(rng.choice((1, 1, 2))):
            i = rng.randrange(len(units))
            c, e = units[i]
            what = rng.choice(("equip", "equip", "char", "order"))
            if what == "equip":
                star = cards.star[e] if e >= 0 else min(cards.star[c], rng.randint(1, 5))
                units[i][1] = rng.choice(equips[star])
            elif what == "char":
                units[i][0] = rng.choice(chars[(cards.star[c], cards.awake(c))])
            else:
                j = rng.randrange(len(units))
                units[i], units[j] = units[j], units[i]
        lineup = tuple((c, e) for c, e in units)
        if space.legal(lineup):
            found.add(lineup)
    return [(x, "vary") for x in sorted(found)]


def starts(space: ValueSpace, rng: random.Random, count: int) -> list[Lineup]:
    """只用 space.chars、space.equips 里的牌随机拼的起点（同 tiers.calib）。"""
    cards = space.cards
    found: list[Lineup] = []
    for _ in range(count * 30):
        if len(found) == count:
            break
        units, left = [], space.budget
        for c in rng.sample(space.chars, min(len(space.chars), space.slots)):
            cost = cards.star[c] * (3 if cards.awake(c) else 1)
            if cost > left:
                continue
            left -= cost
            e = rng.choice(space.equips)
            if rng.random() < 0.5 and cards.star[e] * space.equip <= left:
                left -= cards.star[e] * space.equip
                units.append((c, e))
            else:
                units.append((c, -1))
        if units and space.legal(tuple(units)):
            found.append(tuple(units))
    return found


def theme(args: argparse.Namespace) -> list[tuple[Lineup, str]]:
    """每个主题、第一层的每一档：只用这个主题的牌，从随机的起点爬山，找对这一档的均衡分布得分高的阵容。
    种族：角色全是这一族。体系：角色从带这类词条的里挑（牌少的体系每次再放进一半别的角色），装备同样；
    搜出来不算这个体系的（system）不要。每档每个主题留 finals 套不一样的，得分高的在前。"""
    rng = random.Random(args.seed)
    tiers = mixes(args.tiers)
    cards = tiers[0]["space"].cards
    tag = tags(cards)
    wanted = args.only.split(",") if args.only else list(THEMES)
    found: list[tuple[Lineup, str]] = []
    for tier in tiers:
        space: ValueSpace = tier["space"]
        every = (space.chars, space.equips, space._allowed)
        for name in wanted:
            if name in RACES:
                chars = [c for c in every[0] if name in races(cards, c)]
                equips = list(every[1])
            else:
                chars = [c for c in every[0] if name in tag[c]]
                equips = [e for e in every[1] if name in tag[e]]
                if not chars and not equips:
                    continue  # 这一档还没有这个体系的牌
                # 这个体系的角色不够站满两遍时，再放进一半别的角色（原卡和觉醒版一起放）
                if len({cards.base[c] for c in chars}) < 2 * tier["slots"]:
                    others = sorted({cards.base[c] for c in every[0]} - {cards.base[c] for c in chars})
                    more = set(rng.sample(others, len(others) // 2))
                    chars += [c for c in every[0] if cards.base[c] in more]
                equips += rng.sample([e for e in every[1] if name not in tag[e]], len(every[1]) // 2)
            space.chars, space.equips = sorted(set(chars)), sorted(set(equips))
            space._allowed = set(space.chars) | set(space.equips) | {-1}
            begin = starts(space, rng, args.starts)
            if begin:
                got, value = climb(space, begin, [-1] * len(begin), tier["lineups"], tier["weights"], 25, 24)
                seen: set[Lineup] = set()
                for i in np.argsort(-value):
                    x = got[i]
                    if x in seen or (name not in RACES and system(x, tag) != name):
                        continue
                    seen.add(x)
                    found.append((x, name))
                    if len(seen) == args.finals:
                        break
        space.chars, space.equips, space._allowed = every
        print(f"{tier['slots']}-{tier['star']}-{tier['budget']:g}：共 {len(found)} 套", flush=True)
    return found


def add(args: argparse.Namespace) -> None:
    """候选量强度分、并进对手池（已经有的不重复加），再削薄：同一类、同一个来源、同一格强度分里最多留 keep 套
    （原有的均衡阵容都留着）。主题搜出来的算均衡的那一类，别的算凑出来的。"""
    pool = json.loads(args.pool.read_text())
    n = len(pool["lineups"])
    pool.setdefault("source", ["meta" if k == 0 else "run" for k in pool["kind"]])
    have = {tuple(tuple(u) for u in x) for x in pool["lineups"]}
    fresh: dict[Lineup, str] = {}
    for path in args.files:
        for x, source in json.loads(path.read_text()):
            key = tuple(tuple(u) for u in x)
            if key not in have:
                fresh.setdefault(key, source)
    ruler = Ruler(args.tiers)
    keys = list(fresh)
    rating = ruler.rate(keys)
    for key, score in zip(keys, rating, strict=True):
        pool["lineups"].append([list(u) for u in key])
        pool["rating"].append(round(float(score), 3))
        pool["kind"].append(0 if fresh[key] in THEMES else 1)
        pool["round"].append(-1)
        pool["value"].append(round(worth(ruler.cards, key), 1))
        pool["source"].append(fresh[key])
    rng = random.Random(args.seed)
    cells: dict[tuple, list[int]] = {}
    for i, (score, kind, source) in enumerate(zip(pool["rating"], pool["kind"], pool["source"], strict=True)):
        cells.setdefault((kind, source, round(score / BUCKET)), []).append(i)
    kept = sorted(
        i
        for (_, source, _), rows in cells.items()
        for i in (rows if source == "meta" or len(rows) <= args.keep else rng.sample(rows, args.keep))
    )
    pool = {key: [values[i] for i in kept] if isinstance(values, list) else values for key, values in pool.items()}
    args.pool.write_text(json.dumps(pool))
    print(f"对手池 {n} → 加 {len(keys)} → 削薄后 {len(kept)} 套")
    show(args)


def shift(args: argparse.Namespace) -> None:
    """按来源挪强度分。强度分量的是"对标准的那一组对手打得怎么样"；主题搜出来的阵容路数单一，玩家针对着好打，
    同样的强度分实际更容易。files 是一份 {来源: 好打多少（强度分）}（从带来源的对局里量出来的，见 tools/README.md），
    这个来源的阵容都减去这么多；挪过多少累计记在池的 shift 里。"""
    pool = json.loads(args.pool.read_text())
    delta = json.loads(args.files[0].read_text())
    done = pool.setdefault("shift", {})
    for i, source in enumerate(pool["source"]):
        if source in THEMES and source in delta:
            pool["rating"][i] = round(pool["rating"][i] - delta[source], 3)
    for source in THEMES:
        if source in delta:
            done[source] = round(done.get(source, 0.0) + delta[source], 2)
    args.pool.write_text(json.dumps(pool, ensure_ascii=False))
    print("累计挪了：" + "，".join(f"{k} {v:+.2f}" for k, v in done.items()))


def show(args: argparse.Namespace) -> None:
    pool = json.loads(args.pool.read_text())
    source = pool.get("source") or ["meta" if k == 0 else "run" for k in pool["kind"]]
    edges = [-30, -15, -5, 0, 3, 99]
    print("来源：各强度段的套数（−30、−15、−5、0、3 以上）")
    for name in sorted(set(source)):
        rows = [s for s, x in zip(pool["rating"], source, strict=True) if x == name]
        counts = np.histogram(rows, edges)[0]
        print(f"  {name:10s} {len(rows):6d}：" + " ".join(f"{c:5d}" for c in counts))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["runs", "vary", "theme", "add", "shift", "show"])
    parser.add_argument("files", nargs="*", type=Path, help="runs：对局的文件；add：候选的文件")
    parser.add_argument("--tiers", type=Path, default=OUT)
    parser.add_argument("--pool", type=Path, default=ADVENTURE / "pool.json")
    parser.add_argument("--out", type=Path, help="候选写到哪")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--cap", type=int, default=1500, help="runs：每个回合最多收多少套")
    parser.add_argument("--count", type=int, default=20000, help="vary：做多少套")
    parser.add_argument("--only", default="", help="theme：只做这几个主题（逗号隔开）")
    parser.add_argument("--starts", type=int, default=64, help="theme：每档每个主题几个起点")
    parser.add_argument("--finals", type=int, default=24, help="theme：每档每个主题留几套")
    parser.add_argument("--keep", type=int, default=8, help="add：同一类、同一个来源、同一格强度分里最多留几套")
    args = parser.parse_args()
    if args.command in ("add", "shift", "show"):
        {"add": add, "shift": shift, "show": show}[args.command](args)
        return
    found = {"runs": from_runs, "vary": vary, "theme": theme}[args.command](args)
    args.out.write_text(json.dumps(found))
    print(f"{args.command}：{len(found)} 套 → {args.out}")


if __name__ == "__main__":
    main()
