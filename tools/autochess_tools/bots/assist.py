"""协战规则试验的对照：几批全桌的明细并排比分布（协战几个、走哪一路、带着它胜率差多少、单张、平局和长度）。

用法：uv run python -m autochess_tools.bots.assist <名字> [名字 …]（tools/bots/runs/ 里的，第一个是旧规则）
走哪一路只按牌面的关键字分，不用纸面估算：估算的分量每次重校都变，不能拿来比。
"""

import sys
from collections import Counter, defaultdict
from functools import cache
from multiprocessing import Pool
from typing import Any

import numpy as np

from autochess_tools.bots.estimate import card
from autochess_tools.bots.report import AWAKENED, CARDS, STRIKERS, Row, base, load, mean, strikers
from autochess_tools.data import name

BANDS = {"1–5": range(1, 6), "6–10": range(6, 11), "11–15": range(11, 16), "16 起": range(16, 99)}
BUFFS = ("集结", "支援", "振奋")
GROUPS = ("腐蚀", "狂暴", "庇护坚固", "致命", "增益", "协战", "纯数值")
ROUTE = {"corrode": 0, "rage": 1, "shelter": 2, "sturdy": 2, "lethal": 3, "rally": 4, "support": 4, "inspire": 4}
# 特殊技能按它帮的是哪一路分；没列的（唤醒、多触发、财富、复制……）不偏哪一路
SPECIAL = {
    "shelter": 2, "sturdy": 2, "bless": 2, "halve_noncombat_damage": 2, "halve_pre_battle_damage": 2,
    "immune_lethal": 2, "lethal": 3, "execute": 3, "damage_targets": 0, "on_timing_gain_all": 4, "on_trigger_damage": 4,
}  # fmt: skip
WATCH = ("tiger_tail_whip", "king_cobra", "general", "mammoth", "erlang", "snow_yak", "hydra")
GROWN = 3


@cache
def leaning(card_id: str) -> np.ndarray:
    """一张牌的星级（觉醒算三张）按它的关键字平分给各路；没有关键字的角色、装备算纯数值。"""
    out = np.zeros(len(GROUPS))
    if base(card_id) not in CARDS:
        return out  # 成长装备
    c = card(card_id)
    hits = [ROUTE[s] for key in ("skills_1", "skills_2") if isinstance(c.get(key), dict) for s in c[key]]
    for kind, p in (c.get("special_skills") or {}).items():
        skill = p.get("skill") if isinstance(p, dict) else None
        if kind in SPECIAL or skill in ROUTE:
            hits.append(SPECIAL.get(kind, ROUTE.get(skill or "", 0)))
    value = c["star"] * (GROWN if card_id.endswith(AWAKENED) else 1)
    if hits:
        for k in hits:
            out[k] += value / len(hits)
    elif not c.get("special_skills"):
        out[-1] = value
    return out


@cache
def buffs(card_id: str) -> np.ndarray:
    """增益里三种各占多少：按数值大小不好比，只数有没有，乘星级。"""
    out = np.zeros(len(BUFFS))
    if base(card_id) in CARDS:
        c = card(card_id)
        special = c.get("special_skills") or {}
        skills = {s for key in ("skills_1", "skills_2") if isinstance(c.get(key), dict) for s in c[key]}
        skills |= {p.get("skill") for p in special.values() if isinstance(p, dict)}
        if {"on_timing_gain_all", "on_trigger_damage"} & set(special):
            skills.add("inspire")
        for k, skill in enumerate(("rally", "support", "inspire")):
            out[k] = c["star"] * (GROWN if card_id.endswith(AWAKENED) else 1) * (skill in skills)
    return out


def fine(row: Row) -> int:
    """细分的路：增益按三种里最多的再分；别的不变，接在后面编号。"""
    if row["route"] != 4:
        return row["route"] if row["route"] < 4 else row["route"] + 2
    return 4 + int(sum((buffs(c) for u in row["lineup"] for c in u if c), np.zeros(len(BUFFS))).argmax())


FINE = (*GROUPS[:4], *BUFFS, *GROUPS[5:])


def route(row: Row) -> int:
    """主路：占金币最多的一路。带着协战的整个人（连装备）都算协战。"""
    total = np.zeros(len(GROUPS))
    for unit, equip in row["lineup"]:
        parts = leaning(unit) + (leaning(equip) if equip else 0)
        if strikers({"lineup": [[unit, equip]]}):
            total[5] += sum(
                CARDS[base(c)]["star"] * (GROWN if c.endswith(AWAKENED) else 1)
                for c in (unit, equip)
                if base(c) in CARDS
            )
        else:
            total += parts
    return int(total.argmax()) if total.any() else -1


def spread(shares: list[float]) -> float:
    """约等于几路平分。"""
    p = np.array([x for x in shares if x > 0])
    return float(np.exp(-(p * np.log(p)).sum()))


def fights(turns: list[Row], span: range) -> list[tuple[Row, Row, float]]:
    rows = {(r["seed"], r["swap"], r["turn"], r["seat"]): r for r in turns if r["turn"] in span}
    out = []
    for (seed, swap, turn, seat), a in rows.items():
        b = rows.get((seed, swap, turn, a["foe"]))
        if b and b["foe"] == seat and seat < a["foe"] and a["lineup"] and b["lineup"]:
            out.append((a, b, {"win": 1.0, "loss": 0.0, "draw": 0.5}[a["result"]]))
    return out


def counts(row: Row) -> Counter[str]:
    return Counter(strikers(row)) + Counter({c: 0 for c in STRIKERS})


def logistic(x: np.ndarray, y: np.ndarray, ridge: np.ndarray, groups: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """没有截距的逻辑回归，误差按种子成团算。"""
    w = np.zeros(x.shape[1])
    for _ in range(30):
        p = 1 / (1 + np.exp(-x @ w))
        bread = np.linalg.inv((x * (p * (1 - p))[:, None]).T @ x + np.diag(ridge))
        step = bread @ (x.T @ (y - p) - ridge * w)
        w += step
        if np.abs(step).max() < 1e-7:
            break
    score = x * (y - 1 / (1 + np.exp(-x @ w)))[:, None]
    _, at = np.unique(groups, return_inverse=True)
    meat = np.zeros((at.max() + 1, x.shape[1]))
    np.add.at(meat, at, score)
    return w, np.sqrt(np.diag(bread @ meat.T @ meat @ bread))


def edge(turns: list[Row], span: range) -> dict[str, tuple[float, float, int]]:
    """两边阵容一样值钱、人数一样时，多带一张这个，胜率多几成（对 50%）：{牌: (差, 误差, 场数)}。"""
    found = fights(turns, span)
    every = Counter(c for a, b, _ in found for r in (a, b) for u in r["lineup"] for c in {base(x) for x in u if x})
    names = [c for c, n in every.items() if c in CARDS and n >= 150]
    at = {c: k + 2 for k, c in enumerate(names)}
    x = np.zeros((len(found), len(names) + 2))
    for i, (a, b, _) in enumerate(found):
        mean_value = (a["value"] + b["value"]) / 2
        x[i, 0] = (a["value"] - b["value"]) / mean_value * 5
        x[i, 1] = len(a["lineup"]) - len(b["lineup"])
        for row, sign in ((a, 1), (b, -1)):
            for c in {base(c) for u in row["lineup"] for c in u if c}:
                if c in at:
                    x[i, at[c]] += sign
    w, err = logistic(
        x,
        np.array([y for *_, y in found]),
        np.r_[0.01, 0.01, np.full(len(names), 3.0)],
        np.array([a["seed"] for a, *_ in found]),
    )
    return {c: (1 / (1 + np.exp(-w[k])) - 0.5, err[k] / 4, every[c]) for c, k in at.items()}


def study(run: str) -> dict[str, Any]:  # noqa: PLR0915
    rows = load(run)
    turns = [r for r in rows if r["t"] == "turn"]
    ends = {(r["seed"], r["swap"], r["seat"]): r for r in rows if r["t"] == "end"}
    out: dict[str, Any] = {"局数": len({(r["seed"], r["swap"]) for r in rows})}
    last: dict[Any, Row] = {}
    for r in turns:
        r["route"] = route(r)
        last[r["seed"], r["swap"], r["seat"]] = r
    for band, span in BANDS.items():
        part = [r for r in turns if r["turn"] in span]
        n = len(part)
        many = Counter(min(len(strikers(r)), 3) for r in part)
        out[f"{band} 协战 0/1/2/3+"] = " / ".join(f"{many[k] / n:.0%}" for k in range(4))
        out[f"{band} 幻灵/忍者/苦无"] = " / ".join(f"{mean([c in strikers(r) for r in part]):.0%}" for c in STRIKERS)
        hosts = Counter(base(u) for r in part for u, e in r["lineup"] if e == "kunai")
        out[f"{band} 苦无带在"] = "、".join(
            f"{name(c)}{k / max(1, hosts.total()):.0%}" for c, k in hosts.most_common(5)
        )
    for who, part in (
        *((band, [r for r in turns if r["turn"] in span]) for band, span in BANDS.items()),
        ("前四最后的阵容", [r for k, r in last.items() if ends[k]["rank"] <= 4]),
        ("第一名最后的阵容", [r for k, r in last.items() if ends[k]["rank"] == 1]),
    ):
        seen = Counter(r["route"] for r in part if r["route"] >= 0)
        shares = [seen[k] / seen.total() for k in range(len(GROUPS))]
        out[f"{who} 路数"] = " ".join(f"{g}{s:.0%}" for g, s in zip(GROUPS, shares, strict=True))
        rest = [s / (1 - shares[5]) for k, s in enumerate(shares) if k != 5]
        out[f"{who} 约几路平分"] = f"{spread(shares):.2f}，不算协战的 {spread(rest):.2f}"
        detail = Counter(fine(r) for r in part if r["route"] >= 0)
        shares = [detail[k] / detail.total() for k in range(len(FINE))]
        out[f"{who} 细分"] = (
            " ".join(f"{g}{s:.0%}" for g, s in zip(FINE, shares, strict=True)) + f"；约 {spread(shares):.2f} 路"
        )
        cards = Counter(c for r in part for c in {base(c) for u in r["lineup"] for c in u if c})
        share = np.array(list(cards.values())) / cards.total()
        out[f"{who} 常用几种牌"] = f"{np.exp(-(share * np.log(share)).sum()):.0f}"
        out[f"{who} 最多的牌"] = "、".join(f"{name(c)}{k / len(part):.0%}" for c, k in cards.most_common(8))
        out[f"{who} 留意的"] = "、".join(f"{name(c)}{cards[c] / len(part):.0%}" for c in WATCH)
        out[f"{who} 两个以上虎尾神鞭"] = (
            f"{mean([sum(e == 'tiger_tail_whip' for _, e in r['lineup']) >= 2 for r in part]):.1%}"
        )
        sturdy = [
            any("sturdy" in (card(c).get("special_skills") or {}) for u in r["lineup"] for c in u if base(c) in CARDS)
            for r in part
        ]
        out[f"{who} 有坚固的"] = f"{np.mean(sturdy):.0%}"
    tables = defaultdict(set)
    size = Counter()
    for r in turns:
        if r["turn"] in BANDS["16 起"]:
            tables[r["seed"], r["swap"], r["turn"]].add(r["route"])
            size[r["seed"], r["swap"], r["turn"]] += 1
    out["16 起 同桌几套有几路"] = f"{mean(list(size.values())):.1f} 套 {mean([len(v) for v in tables.values()]):.2f} 路"
    for band, span in list(BANDS.items())[1:]:
        found = edge(turns, span)
        for star, mine in ((3, ("ninja", "kunai")), (4, ("phantom_blade",))):
            peers = sorted(((v[0], c) for c, v in found.items() if CARDS[c]["star"] == star), reverse=True)
            for c in mine:
                if c in found:
                    d, err, n = found[c]
                    place = [x for _, x in peers].index(c) + 1
                    out[f"{band} 同价值多带{name(c)}"] = (
                        f"{d:+.1%} ±{2 * err:.1%}（{star}★ 里第 {place}/{len(peers)}，{n} 套）"
                    )
        best = sorted(found.items(), key=lambda kv: -kv[1][0])
        out[f"{band} 同价值最赚的"] = "、".join(f"{name(c)}{v[0]:+.0%}" for c, v in best[:8])
        out[f"{band} 同价值最亏的"] = "、".join(f"{name(c)}{v[0]:+.0%}" for c, v in best[-8:])
        pairs = [(a, b, y) for a, b, y in fights(turns, span)]
        x = np.zeros((len(pairs), len(GROUPS) + 1))
        for i, (a, b, _) in enumerate(pairs):
            x[i, -1] = (a["value"] - b["value"]) / (a["value"] + b["value"]) * 10
            x[i, a["route"]] += 1
            x[i, b["route"]] -= 1
        w, err = logistic(
            x,
            np.array([y for *_, y in pairs]),
            np.r_[np.full(len(GROUPS), 0.5), 0.01],
            np.array([a["seed"] for a, *_ in pairs]),
        )
        out[f"{band} 同价值各路胜率"] = " ".join(
            f"{g}{1 / (1 + np.exp(-v)):.0%}" for g, v in zip(GROUPS, w, strict=False)
        )
    for band, span in BANDS.items():
        part = [r for r in turns if r["turn"] in span and r["seat"] < r["foe"]]
        secs, engages = [r["secs"] for r in part], [r["engages"] for r in part]
        out[f"{band} 平局"] = f"{mean([r['result'] == 'draw' for r in part]):.1%}"
        out[f"{band} 一场几秒 中位/P90/P99"] = "/".join(f"{np.percentile(secs, q):.0f}" for q in (50, 90, 99))
        out[f"{band} 交战几次 中位/P90/P99"] = "/".join(f"{np.percentile(engages, q):.0f}" for q in (50, 90, 99))
    games = defaultdict(list)
    for (seed, swap, _), r in ends.items():
        games[seed, swap].append((r["rank"], r["turn"]))
    length = [max(t for _, t in g) for g in games.values()]
    out["一局几回合 平均/P10/P90"] = (
        f"{mean(length):.1f} ±{np.std(length) / len(length) ** 0.5:.1f}"
        f" / {np.percentile(length, 10):.0f} / {np.percentile(length, 90):.0f}"
    )
    out["第 8…2 名哪回合出局"] = " ".join(
        f"{mean([t for g in games.values() for k, t in g if k == rank]):.1f}" for rank in range(8, 1, -1)
    )
    return out


def main() -> None:
    runs = sys.argv[1:]
    if not runs:
        raise SystemExit(__doc__)
    with Pool(min(len(runs), 4)) as pool:
        found = pool.map(study, runs)
    for key in dict.fromkeys(k for f in found for k in f):
        print(key)
        for run, f in zip(runs, found, strict=True):
            print(f"    {run:>10}  {f.get(key, '—')}")


if __name__ == "__main__":
    main()
