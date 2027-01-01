"""纸面估算：只看一套阵容自己的卡面，估它值多少"战斗力"。

人机用的是 scripts/core/bot_sense.gd，两边逐项对应（测试核对）。

这里用来校准分量：features 是各项的量，worth 把它们合起来；拿离线模拟的强度分当答案，强度分 ≈ 6.4·log(worth) − 41。
"""

from __future__ import annotations

import json
from functools import cache

import numpy as np

from autochess_tools.data import REPO

PRE, ENTER, ENGAGE = "pre_battle", "on_enter", "on_engage"
PHASES = (PRE, ENTER, ENGAGE)
SKILLS = ("rage", "rally", "support", "inspire", "corrode")
# 第几位轮得到上前的机会；一次上前平均交战几次
REACH = (1.0, 0.95, 0.85, 0.7, 0.55, 0.4, 0.3)
FIGHTS = 1.5

# 各项的分量，同 BotSense 的 W_*；涨出来的（GROWN）越多越不值钱，见 BotSense.GROWTH
WEIGHTS = {
    "strength": 1.0, "rage": 3.5, "rally": 2.35, "support": 2.9, "inspire": 2.7, "corrode": 2.6, "shelter": 1.85,
    "sturdy": 2.3, "lethal": 2.05, "assist": 0.58, "backlash": 0.1, "enemy_backlash": 1.2, "clear": 0.54, "copy": 1.05,
    "half": 1.2, "area": 2.0, "execute": 1.05, "halve": 0.7, "mirror": 3.7, "immune": 1.9,
}  # fmt: skip
GROWN = ("rage", "rally", "support", "inspire")
GROWTH = 2.6
NAMES = list(WEIGHTS)


@cache
def card(card_id: str) -> dict:
    return {c["id"]: c for f in ("cards", "awakened") for c in json.loads((REPO / "data" / f"{f}.json").read_text())}[
        card_id
    ]


@cache
def combine(unit_id: str, equip_id: str) -> dict:
    """角色盖上装备之后：{strength, timings, skills, special}，同 CardDB.combine_data。"""
    c = card(unit_id)
    e = card(equip_id) if equip_id else {}

    def slot(key: str, empty):
        value = e.get(key) or c.get(key) or empty
        return empty if value == "clear" else value

    special = e.get("special_skills") or c.get("special_skills") or {}
    times = special.get("equipment_times", {}).get("amount", 1)
    skills: dict[str, int] = {}
    for key in ("skills_1", "skills_2"):
        scale = times if e.get(key) else 1
        for skill, amount in slot(key, {}).items():
            skills[skill] = skills.get(skill, 0) + amount * scale
    strength = c.get("strength", 0) + e.get("strength", 0) * times
    double = 2 if "double_skills" in special else 1
    return {
        "strength": strength * double,
        "timings": set(slot("timing_1", [])) | set(slot("timing_2", [])),
        "skills": {k: v * double for k, v in skills.items()},
        "special": special,
        "double": double,
    }


def features(lineup: list[list[str]]) -> np.ndarray:  # noqa: PLR0912, PLR0915
    units = [combine(u, e) for u, e in lineup]
    n = len(units)
    out = dict.fromkeys(NAMES, 0.0)
    typical = sum(u["strength"] for u in units) / n + 4.0  # 对面一下大概多重
    base = [[u["skills"].get(s, 0.0) for s in SKILLS] for u in units]
    gain = [0.0] * n  # 战斗里涨的战斗力
    # 场上的被动
    boost = {s: [0.0] * n for s in SKILLS}  # 触发一次自己加多少
    again = [0.0] * n  # 腐蚀多结算几次
    sting = [0.0] * n  # 腐蚀每下多几点
    rounds = {p: [1.0] * n for p in PHASES}
    woken = [0.0] * n
    woken_pre = [0.0] * n
    self_gain = [0.0] * n
    hit = [0.0] * n  # 振奋一次另打几点
    cheer = [0.0] * n
    climb = {"corrode": [0.0] * n, "inspire": [0.0] * n}
    for j, u in enumerate(units):
        for kind, p in u["special"].items():
            if kind == "on_trigger_boost":
                for i in range(j + 1):
                    boost[p["skill"]][i] += p["amount"]
            elif kind == "extra_resolve":
                for i in range(j + 1) if p["scope"] == "allies" else [j]:
                    again[i] += p.get("times", 1)
            elif kind == "on_resolve_bonus":
                for i in range(j + 1):
                    sting[i] += p["amount"]
            elif kind == "on_trigger_raise":
                for i in range(j + 1):
                    climb[p["skill"]][i] += p["amount"]
            elif kind == "on_trigger_damage":
                for i in range(j + 1):
                    hit[i] += p["amount"]
            elif kind == "on_timing_gain_all":
                for i in range(j + 1):
                    cheer[i] += p["amount"]
            elif kind == "extra_round":
                times = p.get("times", 1)
                scope = p["scope"]
                if scope == "self":
                    who = [j]
                elif scope == "allies":
                    who = list(range(j + 1))
                elif scope == "first":
                    who = [0] if j else []
                elif scope == "self_and_second":
                    who = sorted({j, 1}) if n > 1 else [j]
                else:
                    who = list(range(max(0, j - p.get("count", 1)), j + 1))
                for i in who:
                    rounds[p["timing"]][i] += times
    runs = [
        {PRE: rounds[PRE][i], ENTER: REACH[i] * rounds[ENTER][i], ENGAGE: REACH[i] * FIGHTS * rounds[ENGAGE][i]}
        for i in range(n)
    ]
    # 带时机的特殊技能
    for j, u in enumerate(units):
        left = n - j
        for kind, p in u["special"].items():
            if kind in ("sturdy", "shelter", "backlash", "lethal", "assist", "immune_lethal"):
                continue
            times = sum(runs[j][t] for t in p["timings"]) if isinstance(p, dict) and "timings" in p else 0.0
            if kind == "awaken" and j + 1 < n:
                woken[j + 1] += times
                woken_pre[j + 1] += runs[j][PRE] if PRE in p["timings"] else 0.0
            elif kind == "bless" and j + 1 < n:
                out["shelter"] += typical * p["amount"] * times * REACH[j + 1]
            elif kind == "raise_skills":
                for i in range(j, n) if PRE not in p["timings"] else range(n):
                    for k, s in enumerate(SKILLS):
                        if p["skill"] in (s, "any") and base[i][k]:
                            base[i][k] += p["amount"] * min(times, 2.0) * units[i]["double"]
            elif kind == "grant":
                if p["target"] == "self":
                    if p["skill"] in SKILLS:
                        base[j][SKILLS.index(p["skill"])] += p["amount"] * (1 + times) / 2 * u["double"]
                    else:
                        out["sturdy"] += min(p["amount"], typical) * times
                elif p["target"] == "allies":
                    for i in range(j, n):
                        base[i][SKILLS.index(p["skill"])] += p["amount"] * times * units[i]["double"]
                elif p["target"] == "next":
                    out["lethal"] += typical * sum(
                        REACH[i]
                        for i in range(j + 1, min(n, j + 1 + p.get("count", 1)))
                        if "lethal" not in units[i]["special"]
                    )
                elif p["target"] == "enemies":
                    out["enemy_backlash"] += p["amount"] * times * left
            elif kind == "copy_skills":
                out["copy"] += typical * times * p.get("times", 1)
            elif kind == "damage_half_strength":
                out["half"] += typical * times
            elif kind == "damage_targets":
                out["area"] += p["amount"] * p.get("count", 1) * times
            elif kind == "execute":
                out["execute"] += typical * times
            elif kind == "clear_skills":
                out["clear"] += typical * times * p.get("count", 1)
            elif kind == "on_enemy_resolve_gain_all":
                out["mirror"] += p["amount"] * n * n
            elif kind == "gain_skill_sum":
                gain[j] += times * sum(sum(b) for b in base[j:])
    # 基础技能
    seen = {"corrode": 0.0, "inspire": 0.0}
    for i, u in enumerate(units):
        rage, rally, support, inspire, corrode = base[i]
        left = n - i
        plan = [(runs[i][p], p == PRE) for p in PHASES if p in u["timings"]]
        plan += [(woken_pre[i], True), (woken[i] - woken_pre[i], False)]
        for times, before in plan:
            if not times:
                continue
            allies = n if before else left
            if rage:
                out["rage"] += rage * times
                gain[i] += (rage + boost["rage"][i]) * times
            if rally:
                whole = sum(b[1] for b in (base if before else base[i:]))
                out["rally"] += (whole + boost["rally"][i]) * times
                gain[i] += (whole + boost["rally"][i]) * times
            if support and i + 1 < n:
                out["support"] += support * times * REACH[i + 1]
                gain[i + 1] += support * times
            if inspire:
                worth = inspire + climb["inspire"][i] * seen["inspire"]
                out["inspire"] += (worth * allies + hit[i]) * times
                seen["inspire"] += times
            if corrode:
                worth = corrode + sting[i] + climb["corrode"][i] * seen["corrode"]
                out["corrode"] += worth * times * (1 + again[i])
                seen["corrode"] += times
        enters = any(isinstance(p, dict) and ENTER in p.get("timings", []) for p in u["special"].values())
        if enters or (ENTER in u["timings"] and any(base[i])):
            out["inspire"] += cheer[i] * left * runs[i][ENTER]
    for j, u in enumerate(units):
        special = u["special"]
        for kind, p in special.items():
            if kind == "on_trigger_gain":
                self_gain[j] += p["amount"] * seen.get(p["skill"], 0.0)
            elif kind == "on_resolve_gain":
                self_gain[j] += p["amount"] * sum(
                    sum(1 for b in base[i] if b) * sum(runs[i][t] for t in units[i]["timings"]) for i in range(j + 1)
                )
        gain[j] += self_gain[j]
        out["rage"] += self_gain[j] * REACH[j]
        now = u["strength"]
        out["strength"] += now
        out["shelter"] += typical * special.get("shelter", 0) ** 0.8 * REACH[j]
        out["sturdy"] += min(special.get("sturdy", 0), typical) * FIGHTS * REACH[j]
        out["backlash"] -= special.get("backlash", 0) * REACH[j]
        if "lethal" in special:
            out["lethal"] += typical * REACH[j]
        if "assist" in special:
            out["assist"] += (now + gain[j] * 0.5) * sum(REACH[:j]) * FIGHTS
        if "halve_noncombat_damage" in special or "halve_pre_battle_damage" in special:
            out["halve"] += typical * REACH[j]
        if "immune_lethal" in special:
            out["immune"] += typical * REACH[j]
    return np.array([out[k] for k in NAMES])


def worth(lineup: list[list[str]]) -> float:
    """同 BotSense.worth。"""
    if not lineup:
        return 1.0
    parts = dict(zip(NAMES, features(lineup), strict=True))
    body = parts["strength"] + 1.0
    grown = sum(WEIGHTS[k] * parts[k] for k in GROWN)
    fixed = sum(WEIGHTS[k] * parts[k] for k in NAMES if k not in GROWN)
    return max(1.0 + fixed + GROWTH * body * float(np.log1p(grown / (GROWTH * body))), 1.0)
