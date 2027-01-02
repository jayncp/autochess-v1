"""一套阵容是什么打法：看真实贡献，不数关键字。

把阵容里的某一项（集结、腐蚀……，或者某个时机）整个拿掉，离线重打同一阶段的对手，胜率掉多少就是它的贡献。
两个维度：靠什么时机打（TIMES）、靠什么赚（GAINS）；最大的一项是主，第二项有它七成的算双修。

用法：uv run python -m autochess_tools.bots.styles <明细的名字> …（tools/bots/runs/ 里的；规则是现在编译的结算的）
"""

import json
import os
import sys
from collections import Counter
from collections.abc import Callable
from typing import Any

import numpy as np

from autochess_tools.bots.report import Row, load
from autochess_tools.data import REPO

os.environ.setdefault("RAYON_NUM_THREADS", "6")
from autochess_engine import Engine  # noqa: E402

type Lineup = list[list[str]]
type Data = dict[str, Any]

TIMES = {"战前": "pre_battle", "入场": "on_enter", "交战": "on_engage"}
SKILLS = {"狂暴": "rage", "集结": "rally", "支援": "support", "振奋": "inspire", "腐蚀": "corrode"}
# 特殊技能归哪一项；没写的（唤醒、多触发、复制……）自己不算收益，算在它带动的那一项和时机里
KINDS = {
    "on_trigger_damage": "振奋", "on_timing_gain_all": "振奋", "damage_targets": "直伤", "damage_half_strength": "直伤",
    "shelter": "防守", "sturdy": "防守", "bless": "防守", "immune_lethal": "防守",
    "halve_noncombat_damage": "防守", "halve_pre_battle_damage": "防守",
    "lethal": "击杀", "execute": "击杀", "assist": "协战", "clear_skills": "清除",
}  # fmt: skip
GRANTED = {"sturdy": "防守", "shelter": "防守", "lethal": "击杀", "backlash": "直伤"}
GAINS = (*SKILLS, "直伤", "防守", "击杀", "协战", "清除")
STAGES = {"6–10": range(6, 11), "11–15": range(11, 16), "16 起": range(16, 99)}
SAMPLE, PANEL = 2000, 120
DUAL = 0.7
SLIM = 0.02
"""掉不到这么多胜率的不算贡献：全都不到的是拼数值"""


def blank(c: Data) -> str | None:
    """一格清空了怎么写：装备写 clear，不然露出角色自己的；角色就是没有。"""
    return "clear" if c["type"] == "equipment" else None


def without(gain: str) -> Callable[[Data], None]:
    """改一张牌的数据：去掉这一项收益。"""

    def change(c: Data) -> None:
        for key in ("skills_1", "skills_2"):
            if isinstance(c.get(key), dict):
                c[key] = {k: v for k, v in c[key].items() if k != SKILLS.get(gain)} or blank(c)
        special = c.get("special_skills")
        if not isinstance(special, dict):
            return
        left = {}
        for kind, p in special.items():
            skill = p.get("skill") if isinstance(p, dict) else None
            mine = (
                KINDS.get(kind) or next((g for g, s in SKILLS.items() if s == skill), None) or GRANTED.get(skill or "")
            )
            if mine != gain:
                left[kind] = p
        c["special_skills"] = left or blank(c)

    return change


def silent(time: str) -> Callable[[Data], None]:
    """改一张牌的数据：这个时机什么都不触发。"""

    def change(c: Data) -> None:
        for key in ("timing_1", "timing_2"):
            if isinstance(c.get(key), list):
                c[key] = [t for t in c[key] if t != TIMES[time]] or blank(c)
        special = c.get("special_skills")
        if not isinstance(special, dict):
            return
        left = {}
        for kind, p in special.items():
            if isinstance(p, dict) and p.get("timing") == TIMES[time]:
                continue
            if isinstance(p, dict) and "timings" in p:
                rest = [t for t in p["timings"] if t != TIMES[time]]
                if not rest:
                    continue
                left[kind] = p | {"timings": rest}
            else:
                left[kind] = p
        c["special_skills"] = left or blank(c)

    return change


class Ablation:
    """带着每张牌的各种"拿掉一项"的版本的结算。"""

    def __init__(self) -> None:
        cards, awakened = (json.loads((REPO / "data" / f"{f}.json").read_text()) for f in ("cards", "awakened"))
        self.parts = {**{g: without(g) for g in GAINS}, **{t: silent(t) for t in TIMES}}
        extra = list(awakened)
        for part, change in self.parts.items():
            for c in cards + awakened:
                copy = json.loads(json.dumps(c)) | {"id": f"{c['id']}~{part}"}
                change(copy)
                copy = {k: v for k, v in copy.items() if v is not None}
                extra.append(copy)
        self.engine = Engine(str(REPO / "data" / "cards.json"), json.dumps(extra))
        self.index = {c: i for i, c in enumerate(self.engine.ids())}

    def known(self, lineup: Lineup) -> bool:
        return all(not c or c in self.index for u in lineup for c in u)

    def encode(self, lineups: list[Lineup], part: str = "") -> np.ndarray:
        out = np.full((len(lineups), 7, 2), -1, np.int32)
        tail = f"~{part}" if part else ""
        for i, lineup in enumerate(lineups):
            for k, (unit, equip) in enumerate(lineup):
                out[i, k] = self.index[unit + tail], self.index[equip + tail] if equip else -1
        return out

    def drops(self, lineups: list[Lineup], panel: list[Lineup]) -> tuple[np.ndarray, np.ndarray]:
        """(每套的胜率, 每套拿掉每一项掉多少胜率)，列的先后是 GAINS、TIMES。"""
        foes = self.encode(panel)
        whole = np.asarray(self.engine.cross(self.encode(lineups), foes)).mean(1)
        cut = [np.asarray(self.engine.cross(self.encode(lineups, p), foes)).mean(1) for p in self.parts]
        return whole, whole[:, None] - np.array(cut).T


def label(drop: np.ndarray, names: tuple[str, ...]) -> tuple[str, str]:
    """(主, 副)：副是双修的那一项，没有是 ""；都没什么贡献是 ("数值", "")。"""
    order = np.argsort(-drop)
    if drop[order[0]] < SLIM:
        return "数值", ""
    second = drop[order[1]] >= max(DUAL * drop[order[0]], SLIM)
    return names[order[0]], names[order[1]] if second else ""


def spread(counts: Counter[str]) -> float:
    """约等于几种平分。"""
    p = np.array(list(counts.values())) / counts.total()
    return float(np.exp(-(p * np.log(p)).sum()))


def classify(rows: list[Row], ablation: Ablation, rng: np.random.Generator) -> list[Row]:
    """从同一阶段的里抽 SAMPLE 套，对手是同一阶段抽的 PANEL 套；每行添上 time、gain（主、副）、style、drop。"""
    rows = [rows[i] for i in rng.choice(len(rows), min(SAMPLE, len(rows)), replace=False)]
    panel = [rows[i]["lineup"] for i in rng.choice(len(rows), min(PANEL, len(rows)), replace=False)]
    whole, drops = ablation.drops([r["lineup"] for r in rows], panel)
    for r, w, d in zip(rows, whole, drops, strict=True):
        r["gain"], r["time"] = label(d[: len(GAINS)], GAINS), label(d[len(GAINS) :], tuple(TIMES))
        r["style"] = ("混合" if r["time"][1] else r["time"][0]) + r["gain"][0]
        r["drop"], r["win"] = d, w
    return rows


def main() -> None:
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    ablation = Ablation()
    for run in sys.argv[1:]:
        print(f"## {run}")
        turns = [r for r in load(run) if r["t"] == "turn" and r["lineup"] and ablation.known(r["lineup"])]
        for stage, span in STAGES.items():
            rows = classify([r for r in turns if r["turn"] in span], ablation, np.random.default_rng(1))
            n = len(rows)

            def show(counts: Counter[str], top: int = 12, n: int = n) -> str:
                return " ".join(f"{k}{v / n:.0%}" for k, v in counts.most_common(top) if v / n >= 0.01)

            styles = Counter(r["style"] for r in rows)
            print(f" {stage}：时机 {show(Counter('混合' if r['time'][1] else r['time'][0] for r in rows))}")
            dual = np.mean([bool(r["gain"][1]) for r in rows])
            print(f"   收益 {show(Counter(r['gain'][0] for r in rows))}；双修 {dual:.0%}")
            means = np.array([r["drop"] for r in rows]).mean(0)
            parts = zip((*GAINS, *TIMES), means, strict=True)
            print(
                "   拿掉后平均掉 "
                + " ".join(f"{k}{v:.0%}" for k, v in sorted(parts, key=lambda kv: -kv[1]) if v >= 0.005)
            )
            wins = {k: np.mean([r["win"] for r in rows if r["style"] == k]) for k in styles}
            print(
                f"   约 {spread(styles):.1f} 种，占 3% 以上的 {sum(v / n >= 0.03 for v in styles.values())} 种：",
                end="",
            )
            print("、".join(f"{k}{v / n:.0%}（胜{wins[k]:.0%}）" for k, v in styles.most_common(12)))


if __name__ == "__main__":
    main()
