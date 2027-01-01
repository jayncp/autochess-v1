"""竞技场的明细（just bot-arena 写的 JSONL）做成统计和一页曲线。

用法：just bot-report <名字> [名字 …]（tools/bots/runs/ 里的，不带后缀）；几份一起给时按"人机"合在一起看，
一桌里正好两种人机、各一半的那一份另做成对比较。曲线写到 tools/bots/runs/<第一个名字>.html。
"""

import json
import sys
from collections import Counter, defaultdict
from itertools import combinations
from pathlib import Path
from typing import Any

import numpy as np

from autochess_tools.data import REPO, name

RUNS = REPO / "tools" / "bots" / "runs"
AWAKENED = "_awakened"
MID = range(8, 13)
LATE = range(15, 30)
BANDS = [(1, 5), (6, 10), (11, 15), (16, 30)]
# 看作同一类阵容：角色（不分觉醒）的交集占并集这么多
SAME = 0.5
# 一张牌出现在超过这么多成的阵容里就报警
ALARM = 0.5
# 一个回合里还有这么多座位的数据才画，少了只剩赢家，曲线会骗人
MIN_ROWS = 20

type Row = dict[str, Any]


def load(run: str) -> list[Row]:
    with (RUNS / f"{run}.jsonl").open(encoding="utf-8") as f:
        return [json.loads(line) for line in f]


def base(card: str) -> str:
    return card.removesuffix(AWAKENED)


def units(row: Row) -> set[str]:
    return {base(unit[0]) for unit in row["lineup"]}


def cards(row: Row) -> set[str]:
    """角色和装备，不分觉醒。"""
    return {base(card) for unit in row["lineup"] for card in unit if card}


def presence(rows: list[Row]) -> list[tuple[str, float]]:
    """每张牌（角色、装备）出现在几成的阵容里，从多到少。"""
    seen = Counter(c for r in rows for c in cards(r))
    return [(c, n / len(rows)) for c, n in seen.most_common()]


def awakened(row: Row) -> int:
    return sum(u.endswith(AWAKENED) for u, _ in row["lineup"])


def similar(a: set[str], b: set[str]) -> float:
    return len(a & b) / len(a | b) if a | b else 1.0


def kinds(lineups: list[set[str]]) -> int:
    """分成几类：从前往后，和哪一类的头一个像就归哪一类。"""
    heads: list[set[str]] = []
    for lineup in lineups:
        if all(similar(lineup, head) < SAME for head in heads):
            heads.append(lineup)
    return len(heads)


def mean(values: list[float]) -> float:
    return float(np.mean(values)) if values else float("nan")


def paired(rows: list[Row]) -> None:
    """同一个种子两局、两种人机对调座位：每个种子算一个差，区间是种子的自助抽样。"""
    ends = [r for r in rows if r["t"] == "end"]
    bots = sorted({r["p"] for r in ends})
    if len(bots) != 2 or {r["swap"] for r in ends} != {0, 1}:
        return
    a, b = bots
    by_seed: dict[int, dict[str, list[int]]] = defaultdict(lambda: defaultdict(list))
    for r in ends:
        by_seed[r["seed"]][r["p"]].append(r["rank"])
    ranks = np.array([np.mean(s[b]) - np.mean(s[a]) for s in by_seed.values()])
    tops = np.array([np.mean(np.array(s[b]) <= 4) - np.mean(np.array(s[a]) <= 4) for s in by_seed.values()])
    draws = np.random.default_rng(0).integers(0, len(ranks), (4000, len(ranks)))
    low, high = np.percentile(ranks[draws].mean(1), [2.5, 97.5])
    tail = np.sort(ranks)[::-1][: max(1, len(ranks) // 10)]
    print(f"\n成对比较（{len(ranks)} 个种子，各打两局对调座位）：{b} 减 {a}")
    print(f"  平均名次差 {ranks.mean():+.2f}（95% 区间 {low:+.2f} 到 {high:+.2f}，负的是 {b} 强）")
    print(f"  前四的比例差 {tops.mean():+.1%}")
    print(f"  按种子的差散开 {ranks.std():.2f}；对 {b} 最差的一成种子平均 {tail.mean():+.2f}")


def league(rows: list[Row]) -> None:
    """混桌：每种人机的平均名次，从强到弱。"""
    turns, ends = defaultdict(list), defaultdict(list)
    for r in rows:
        (turns if r["t"] == "turn" else ends)[r["p"]].append(r)
    print(
        "平均名次 ±标准误   前四  第一   座位   回合开始的金币 5/9/13/17   等级 5/9/13/17"
        "   觉醒 9/13/17   步数 中位/P90   没做完"
    )
    for bot, mine in sorted(ends.items(), key=lambda kv: mean([r["rank"] for r in kv[1]])):
        ranks = [r["rank"] for r in mine]
        at = {t: [r for r in turns[bot] if r["turn"] == t] for t in (5, 9, 13, 17)}
        awake = "/".join(f"{mean([awakened(r) for r in at[t]]):.1f}" for t in (9, 13, 17))
        gold = "/".join(f"{mean([r['gold'] for r in v]):.0f}" for v in at.values())
        level = "/".join(f"{mean([r['level'] for r in v]):.1f}" for v in at.values())
        steps = [sum(r["ops"].values()) for r in turns[bot]]
        cut = mean([r["cut"] for r in turns[bot]])
        print(
            f"{mean(ranks):.2f} ±{np.std(ranks) / len(ranks) ** 0.5:.2f}   {mean([r <= 4 for r in ranks]):>4.0%}"
            f"  {mean([r == 1 for r in ranks]):>4.0%}  {len(ranks):>5}   {gold:>12}   {level:>15}   {awake}"
            f"   {np.median(steps):.0f}/{np.percentile(steps, 90):.0f}   {cut:.1%}   {bot}"
        )


ROUTES = ["狂暴", "集结", "振奋支援", "腐蚀", "防守", "协战致命"]


def routes(turns: list[Row]) -> None:
    """走哪一路：各路占多少、同桌几路、偏爱的和走的对不对得上。"""
    for title, span in (("中期", MID), ("后期", LATE)):
        part = [r for r in turns if r["turn"] in span and r.get("route", -1) >= 0]
        if not part:
            continue
        seen = Counter(r["route"] for r in part)
        tables = defaultdict(list)
        for r in part:
            tables[r["seed"], r["swap"], r["turn"]].append(r["route"])
        fans = [r for r in part if r["likes"] >= 0]
        luck = mean([seen[r["likes"]] / len(part) for r in fans])
        print(
            f"  {title}走哪一路："
            + "，".join(f"{ROUTES[k]} {n / len(part):.0%}" for k, n in seen.most_common())
            + "；同桌 "
            f"{mean([len(g) for g in tables.values()]):.1f} 套有 {mean([len(set(g)) for g in tables.values()]):.1f} 路"
            + (
                f"；有偏爱的走成了 {mean([r['route'] == r['likes'] for r in fans]):.0%}（碰巧是 {luck:.0%}）"
                if fans
                else ""
            )
        )


def summary(label: str, turns: list[Row], ends: list[Row]) -> None:
    ranks = [r["rank"] for r in ends]
    print(f"\n== {label}：{len(ends)} 个座位 ==")
    top, champion = mean([r <= 4 for r in ranks]), mean([r == 1 for r in ranks])
    print(f"  平均名次 {mean(ranks):.2f}，前四 {top:.0%}，第一 {champion:.0%}")
    print(
        "  回合      操作 中位/P90/最多   看人   真人要几秒 中位/P90   能用几秒"
        "   用掉几成 中位/P90   没做完   胜率   点准备"
    )
    for first, last in BANDS:
        part = [r for r in turns if first <= r["turn"] <= last]
        if not part:
            continue
        steps = [sum(r["ops"].values()) for r in part]
        work = [r["work"] for r in part]
        use = [r["work"] / r["budget"] for r in part]
        print(
            f"  {first:>2}–{last:<2}     {np.median(steps):>4.0f} /{np.percentile(steps, 90):>3.0f} /{max(steps):>3}"
            f"      {mean([r['looks'] for r in part]):>4.1f}   {np.median(work):>8.0f} /{np.percentile(work, 90):>3.0f}"
            f"   {mean([r['budget'] for r in part]):>10.0f}"
            f"   {np.median(use):>10.0%} /{np.percentile(use, 90):>4.0%}   {mean([r['cut'] for r in part]):>8.1%}"
            f"   {mean([r['result'] == 'win' for r in part]):>4.0%}   {mean([r['done'] >= 0 for r in part]):>5.0%}"
        )
    every = Counter()
    for r in turns:
        every.update(r["ops"])
    print("  每回合平均：" + "，".join(f"{op} {n / len(turns):.2f}" for op, n in every.most_common()))
    games = defaultdict(list)
    for r in turns:
        games[r["seed"], r["swap"], r["turn"]].append(units(r))
    for title, span in (("中期", MID), ("后期", LATE)):
        part = [r for r in turns if r["turn"] in span]
        if not part:
            continue
        tables = [g for (_, _, t), g in games.items() if t in span and len(g) > 1]
        seen = Counter(u for r in part for u in units(r))
        share = np.array(list(seen.values())) / sum(seen.values())
        print(
            f"  {title}（第 {span.start}–{min(span.stop - 1, max(r['turn'] for r in part))} 回合）：同桌两套的相似度 "
            f"{mean([similar(a, b) for g in tables for a, b in combinations(g, 2)]):.2f}，"
            f"{mean([len(g) for g in tables]):.1f} 套分成 {mean([kinds(g) for g in tables]):.1f} 类，"
            f"常用角色约 {np.exp(-(share * np.log(share)).sum()):.0f} 种；"
            "最多：" + "、".join(f"{name(u)} {n / len(part):.0%}" for u, n in seen.most_common(6))
        )
        shown = presence(part)
        over = [f"{name(c)} {x:.0%}" for c, x in shown if x > ALARM]
        alarm = "警报，" + "、".join(over) if over else "没有"
        print(f"    单张牌（连装备）出现率过半的：{alarm}；最高 {name(shown[0][0])} {shown[0][1]:.0%}")
    routes(turns)
    last = {(r["seed"], r["swap"], r["seat"]): r for r in turns}
    print(
        "  沉默的毛病（每回合平均几张）："
        f"空着卡位、手牌里有角色 {mean([r['empty'] for r in turns]):.2f}；"
        f"角色没装备、手牌里有装备 {mean([r['bare'] for r in turns]):.2f}；"
        f"到点替它选 {mean([r['auto'] for r in turns]):.2f}；"
        f"出局那回合开战时还剩 {mean([r['left'] for r in last.values()]):.0f} 金币"
    )


CURVES = [
    ("gold", "回合开始时的金币"),
    ("left", "开战时剩下的金币"),
    ("level", "等级"),
    ("value", "阵容值多少金币"),
    ("rate", "阵容的强度分"),
    ("life", "生命（还活着的）"),
    ("win", "胜率"),
    ("steps", "操作步数"),
    ("use", "时间用掉几成（按真人的账）"),
    ("alive", "还活着的比例"),
]


def curves(by_bot: dict[str, tuple[list[Row], list[Row]]]) -> dict[str, dict[str, list]]:
    """{曲线: {人机: [[回合, P25, 平均, P75] …]}}"""
    out: dict[str, dict[str, list]] = {key: {} for key, _ in CURVES}
    for bot, (turns, ends) in by_bot.items():
        for r in turns:
            r["win"] = float(r["result"] == "win")
            r["steps"] = sum(r["ops"].values())
            r["use"] = r["work"] / r["budget"]
        by_turn = defaultdict(list)
        for r in turns:
            by_turn[r["turn"]].append(r)
        for key, _ in CURVES:
            line = []
            for turn, part in sorted(by_turn.items()):
                if key == "alive":
                    line.append([turn, *[len(part) / len(ends)] * 3])
                    continue
                values = [r[key] for r in part if r[key] is not None]
                if len(values) >= MIN_ROWS:
                    low, high = np.percentile(values, [25, 75])
                    if key == "win":
                        low = high = mean(values)
                    line.append([turn, float(low), mean(values), float(high)])
            out[key][bot] = line
    return out


def table(data: dict[str, dict[str, list]], turns: list[int]) -> None:
    print("\n随回合的曲线（平均）")
    for key, title in CURVES:
        for bot, line in data[key].items():
            at = {p[0]: p[2] for p in line}
            cells = "".join(f"{at[t]:>7.2f}" if t in at else "      —" for t in turns)
            print(f"  {title if bot == next(iter(data[key])) else '':　<14}{bot:>10}{cells}")
    print("  回合：" + " ".join(str(t) for t in turns))


def main() -> None:
    files = {run: load(run) for run in sys.argv[1:]}
    if not files:
        raise SystemExit("用法：just bot-report <名字> [名字 …]")
    by_bot: dict[str, tuple[list[Row], list[Row]]] = {}
    for run, rows in files.items():
        if len({r["p"] for r in rows}) > 2:
            league(rows)
            return
        for bot in sorted({r["p"] for r in rows}):
            label = bot if len(files) == 1 else f"{run}/{bot}"
            mine = [r for r in rows if r["p"] == bot]
            by_bot[label] = [r for r in mine if r["t"] == "turn"], [r for r in mine if r["t"] == "end"]
            summary(label, *by_bot[label])
        paired(rows)
    data = curves(by_bot)
    table(data, [1, 3, 5, 7, 9, 11, 13, 15, 17, 19])
    page = (Path(__file__).parent / "report.html").read_text(encoding="utf-8")
    target = RUNS / f"{sys.argv[1]}.html"
    payload = {"title": "、".join(files), "bots": list(by_bot), "curves": [[t, data[k]] for k, t in CURVES]}
    target.write_text(page.replace("__DATA__", json.dumps(payload, ensure_ascii=False)), encoding="utf-8")
    print(f"\n曲线：{target}")


if __name__ == "__main__":
    main()
