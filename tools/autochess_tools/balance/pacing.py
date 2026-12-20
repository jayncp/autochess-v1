"""一局里钱怎么花（docs/plans/archive/opponent-model.md 3.6，试验）：战斗查第一层的表，从最后一回合往前推，
算出每种局面下最好的选择和通关的概率，再按这套选择往后推一遍，得到各项指标。

状态：回合、生命、等级和经验、金币、阵容的价值、以前的等级和现在的等级各看过几次商店（手里攒了多宽的牌）。
每回合的选择：升不升级（一次一整级）、把阵容的价值提到哪一档、花几个金币刷新、带几张财富牌、选弱的还是强的。

用法（在 tools/ 下）：
  uv run --group balance python -m autochess_tools.balance.pacing [--tiers 目录] [--set 名字=值 …]
  uv run --group balance python -m autochess_tools.balance.pacing --scan 候选.json --out 结果.jsonl
"""

import argparse
import itertools
import json
import math
import sys
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass, field, replace
from pathlib import Path

import numba
import numpy as np
from numba import njit, prange

from autochess_tools import data
from autochess_tools.balance import DATA
from autochess_tools.balance.tiers import EQUIP, NOW, OLD, OUT

ROUNDS = 20
GOLD = 100
"""金币的上限（再多也记成这么多）"""
VALUES = np.array([0, 3, 4, 5, 6, 8, 10, 12, 14, 17, 20, 24, 28, 33, 38, 44, 50, 58, 66, 75, 85, 95, 105, 118])
"""阵容价值的档"""
REFRESH = np.array([0, 1, 2, 4, 8, 16])
"""一回合花几个金币刷新"""
PLAYER = [(4, 1), (5, 2), (5, 3), (5, 4), (6, 4), (6, 5), (7, 5)]
"""玩家 1–7 级各拿第一层的哪一种档位当尺子：（上阵人数，最高星级）"""
PACK = {"s1": 1, "s2": 2, "race": 2.3, "equip": 2.3 * EQUIP, "s3": 3, "high": 3.9, "s4": 4, "s5": 5}
"""卡包折成的价值（也就是金币：角色原价卖出）"""
RELEASE = {1: [1, 2, 3], 2: [1, 2, 4, 6], 3: [1, 3, 5, 7, 9]}
"""天赋的释放：选了之后第 1、2、… 个回合对手累计加到多少"""
TALENT_ROUNDS = (3, 7, 11)
MODES = {"best": 0, "saver": 1, "spender": 2, "weak": 3, "strong": 4, "wealth": 5, "leveler": 6}
"""打法：最优；只吃利息（不让利息掉档）；每回合花光（留不到 10）；只打弱的；只打强的；前 13 回合能带的财富牌都带；
升得起级就升"""
SHAPES = {
    1: [(4, 1)], 2: [(4, 1)], 3: [(4, 1), (4, 2)],
    4: [(5, 2), (4, 2)], 5: [(5, 2), (4, 3)],
    6: [(5, 3), (4, 3)], 7: [(5, 3), (4, 4), (6, 3)], 8: [(5, 3), (4, 4), (6, 3)],
    9: [(6, 4), (5, 4), (6, 3)], 10: [(6, 4), (5, 4), (7, 3)], 11: [(6, 4), (5, 5), (7, 4)],
    12: [(6, 4), (5, 5), (7, 4)], 13: [(6, 4), (5, 5), (7, 4)], 14: [(6, 4), (6, 5), (7, 4)],
    15: [(7, 5), (6, 5), (7, 4)], 16: [(7, 5), (6, 5), (7, 4)], 17: [(7, 5), (6, 5), (7, 4)],
    18: [(7, 5), (6, 5)], 19: [(7, 5), (6, 5)], 20: [(7, 5), (6, 5)],
}  # fmt: skip
"""每回合对手的几种长相（上阵人数，最高星级），第一种是主要的；几种的强度分一样，够不着的不要"""
WEALTH = [
    ("character", 1, 0.9), ("equipment", 1, 1.0), ("character", 2, 1.6), ("character", 2, 2.0),
    ("character", 2, 1.7), ("equipment", 2, 1.7), ("equipment", 2, 1.5), ("equipment", 3, 2.5),
]  # fmt: skip
"""财富牌：种类、星级、每场给几个金币（第一层 wealth.json 各档的平均）"""


@dataclass
class Params:
    """模型的参数（计划 3.3）和第二层自己的几个近似。"""

    start: float = 3.0
    """第 1 回合弱对手的价值（4 人、1★）"""
    end: float = 95.0
    """第 20 回合弱对手的价值（7 人、5★；天赋按金、金、彩算在里面）：差一点大成"""
    mid: float = 9.0
    """弱对手的强度涨得最快的回合"""
    width: float = 3.0
    """越小，中间越陡、两头越平"""
    lift: float = 0.0
    """前中期的基线：弱对手的强度分在第 7 回合前后多加这么多，往两头平滑地减到 0（加 1 分约是胜率的赔率变成 2.7 倍）"""
    k: dict[int, float] = field(default_factory=lambda: {1: 0.5, 3: 0.9, 6: 2.4, 13: 2.4, 15: 0.6, 17: 0.6, 20: 1.7})
    """强弱的差 = k × 奖励的差"""
    xp: tuple[int, ...] = (5, 10, 25, 30, 45, 60)
    """升到下一级要的经验"""
    free: int = 3
    """每回合白送的经验"""
    order: tuple[int, int, int] = (2, 2, 3)
    """三次天赋的品质（1 银、2 金、3 彩）"""
    shops: float = 1
    """每回合不花钱能看几次商店（1 是现在的规则；多出来的就是送的刷新）"""
    income: float = 5
    """每回合给的金币"""
    interest: int = 3
    """利息的上限"""
    packs: float = 1.0
    """赢了给的卡包和金币整体乘多少"""
    life: int = 5
    comp: int = 5
    """掉血补偿"""
    talent_gold: tuple[int, int, int] = (10, 20, 30)
    """银、金、彩的天赋折成几个金币"""
    price: float = 1.05
    """每 1 点价值要花几个金币（装备打了折，所以略多于 1）"""
    memory: float = 0.9
    """看过的商店每过一回合还剩多少有用（牌不会全留在手里）"""
    tries: float = 2.0
    """输了能重来：一场最多打几次"""
    skill: float = 0.4
    """第一次打：看到对手之后针对着调整，能拿到"从主力阵容改几步里最好的"的几成（0 是不针对）"""
    again: float = 0.9
    """输了重来：认真针对着调，能拿到几成"""
    mask: float = 0.0
    """对手的阵容遮住多少（0 全看得到，1 全遮住）；只影响每场的第一次，输了重来就看到了"""
    bother: float = 0.01
    """玩家嫌重来麻烦：每重来一次相当于通关的概率少这么多（只影响怎么选，不影响报出来的通关率）"""
    spare: float = 0.005
    """通关时每多剩一条命相当于通关的概率多这么多（同上）"""
    slip: float = 0.0
    """每回合有这么大的概率什么都不做（不升级、不买牌、不刷新，打弱的）：不那么会玩的玩家"""
    wealth_max: int = 2
    """最多带几张财富牌"""
    wealth_loss: float = 0.08
    """每带一张财富牌，阵容相当于少了多少价值"""
    scale_s: float = 1.0
    """强弱的差整体乘多少（试敏感度用）"""

    def lerp(self, anchors: dict[int, float], r: int) -> float:
        keys = sorted(anchors)
        for lo, hi in itertools.pairwise(keys):
            if lo <= r <= hi:
                return anchors[lo] + (anchors[hi] - anchors[lo]) * (r - lo) / (hi - lo)
        raise ValueError(r)

    def weak_pack(self, r: int) -> float:
        if r <= 3:
            return PACK["s1"]
        if r <= 6:
            return PACK["s2"]
        if r <= 9:
            return (PACK["race"] + PACK["equip"]) / 2
        return PACK["s3"] if r <= 14 else PACK["high"]

    def strong_pack(self, r: int) -> float:
        if r <= 2:
            return PACK["s2"] + 1
        if r == 3:
            return PACK["race"] + 1
        if r <= 6:
            return (PACK["race"] + PACK["equip"]) / 2 + 2
        if r <= 9:
            return PACK["s3"] + 3
        if r <= 12:
            return PACK["high"] + 4
        if r <= 14:
            return PACK["s4"] + 5
        return PACK["s5"] + (8 if r <= 17 else 6)

    def release(self, r: int) -> float:
        total = 0
        for at, quality in zip(TALENT_ROUNDS, self.order, strict=True):
            if r > at:
                steps = RELEASE[quality]
                total += steps[min(r - at, len(steps)) - 1]
        return total

    def curve(self, r: int) -> float:
        """弱对手的强度走到哪了：第 1 回合 0，第 20 回合 1，中间是一条平滑的 S 形。"""

        def s(x: float) -> float:
            return 1 / (1 + math.exp(-(x - self.mid) / self.width))

        return (s(r) - s(1)) / (s(ROUNDS) - s(1))

    def opponents(self, battle: "Battle") -> list[list[list[tuple[int, float]]]]:
        """每回合弱、强对手的几种长相：[回合][弱/强] 是一串（档位的序号，价值）。"""
        lo = battle.rating(battle.config[(4, 1)], self.start)
        hi = battle.rating(battle.config[(7, 5)], self.end)
        out = []
        for r in range(1, ROUNDS + 1):
            want = lo + (hi - lo) * self.curve(r) + self.lift * math.exp(-(((r - 7) / 3.5) ** 2))
            # 主要的长相：这一回合的第一种；它的档够不着这个强度时，往前面的回合找（再不行往后面找）
            nearby = [x for rr in [*range(r, 0, -1), *range(r + 1, ROUNDS + 1)] for x in SHAPES[rr]]
            covers = [
                x
                for x in nearby
                if battle.score_of[battle.config[x]][0] <= want <= battle.score_of[battle.config[x]][-1]
            ]
            first = battle.config[(covers or nearby)[0]]
            shapes = [first] + [battle.config[x] for x in SHAPES[r] if battle.config[x] != first]
            main = shapes[0]
            weak = battle.value_at(main, want)
            # 曲线是按金、金、彩的天赋定的；别的天赋顺序差多少就加减多少
            weak += self.release(r) - replace(self, order=(2, 2, 3)).release(r)
            gap = self.lerp(self.k, r) * (self.strong_pack(r) - self.weak_pack(r)) * self.scale_s
            pair = []
            for base in (weak, weak + gap):
                value = max(base, 1.0)
                score = battle.rating(main, value)
                # 别的长相：强度分够得着的才要（夹到档的两头就不是同一个强度了）
                fits = [d for d in shapes[1:] if battle.score_of[d][0] <= score <= battle.score_of[d][-1]]
                pair.append([(main, value)] + [(d, battle.value_at(d, score)) for d in fits])
            out.append(pair)
        return out


def logit(p: float) -> float:
    p = min(0.99, max(0.01, p))
    return math.log(p / (1 - p))


class Battle:
    """第一层的表：各档之间的胜率配成的强度分（胜率 ≈ 1 / (1 + exp(−分差))），和玩家摆阵的校准。"""

    def __init__(self, tiers: Path) -> None:
        tables = json.loads((tiers / "tables.json").read_text())
        self.win = np.array(tables["win"])
        self.config: dict[tuple[int, int], int] = {}
        self.index: list[list[int]] = []
        self.budget: list[list[float]] = []
        for i, tier in enumerate(tables["tiers"]):
            c = self.config.setdefault((tier["slots"], tier["star"]), len(self.config))
            if c == len(self.index):
                self.index.append([])
                self.budget.append([])
            self.index[c].append(i)
            self.budget[c].append(tier["budget"])
        self.score_of = self.fit()
        # 玩家摆阵的校准（tiers.respond）：每个玩家的档位一串预算，每个预算一张 (以前, 现在) 的表
        self.calibrated: dict[int, list[float]] = {}
        self.seen: dict[int, list[np.ndarray]] = {}
        self.blind: dict[int, list[np.ndarray]] = {}
        rows = [json.loads(path.read_text()) for path in tiers.glob("respond.*.json")]
        for row in sorted(rows, key=lambda x: x["budget"]):
            c = self.config[(row["slots"], row["star"])]
            assert row["old"] == OLD and row["now"] == NOW
            shape = (len(OLD), len(NOW))
            seen = np.array([x if x is not None else np.nan for x in row["seen"][:-1]]).reshape(shape)
            blind = np.array([x if x is not None else np.nan for x in row["blind"][:-1]]).reshape(shape)
            for table in (seen, blind):  # 1 级没有"以前的等级"：照抄以前是 0 的那一行
                table[np.isnan(table)] = np.broadcast_to(table[0], shape)[np.isnan(table)]
            # 遮住的那一列搜得不够（所有牌都能用时也到不了 0.5）：拿所有牌都能用时的得分当分母
            top = max(row["blind"][-1], float(blind.max()), 1e-6)
            self.calibrated.setdefault(c, []).append(row["budget"])
            self.seen.setdefault(c, []).append(seen)
            self.blind.setdefault(c, []).append(np.minimum(0.5, blind * 0.5 / top))

    def fit(self) -> list[np.ndarray]:
        """强度分：只用胜率在 3%–97% 之间的一对对来配。每种档位里按价值单调。"""
        n = len(self.win)
        rows, rhs = [], []
        for i in range(n):
            for j in range(i + 1, n):
                p = (self.win[i, j] + 1 - self.win[j, i]) / 2
                if 0.03 < p < 0.97:
                    row = np.zeros(n)
                    row[i], row[j] = 1, -1
                    rows.append(row)
                    rhs.append(math.log(p / (1 - p)))
        rows.append(np.ones(n) * 1e-3)
        rhs.append(0.0)
        score = np.linalg.lstsq(np.array(rows), np.array(rhs), rcond=None)[0]
        return [np.maximum.accumulate(score[idx]) + np.arange(len(idx)) * 1e-6 for idx in self.index]

    def rating(self, c: int, value: float) -> float:
        """c 档位、价值 value 的均衡阵容的强度分（比最低的一档还低按斜率往下推，比最高的一档还高不再涨）。"""
        x, y = self.budget[c], self.score_of[c]
        if value < x[0]:
            return float(y[0] + (y[1] - y[0]) / (x[1] - x[0]) * (value - x[0]))
        return float(np.interp(value, x, y))

    def value_at(self, c: int, score: float) -> float:
        """c 档位里强度分是 score 的价值（夹在档的范围里）。"""
        return float(np.interp(score, self.score_of[c], self.budget[c]))

    def player(self, params: Params, take: float) -> np.ndarray:
        """玩家的强度分，形状 (财富牌, 7 级, 价值, 以前, 现在)：尺子上这个价值的分，加上摆阵的得分折成的分差
        （take：看到对手之后针对着摆，能拿到最好回应的几成）。
        等级高的也摆得出等级低的阵容，所以取到这一级为止最高的。"""
        out = np.full((params.wealth_max + 1, 7, len(VALUES), len(OLD), len(NOW)), -60.0)
        for level, key in enumerate(PLAYER):
            c = self.config[key]
            budgets = self.calibrated[c]
            for b, value in enumerate(VALUES):
                if value < self.budget[c][0] and level > 0 or value == 0:
                    continue  # 比这把尺子最低的一档还低：用等级低的尺子
                at = float(np.interp(value, budgets, np.arange(len(budgets))))
                i = min(int(at), len(budgets) - 2) if len(budgets) > 1 else 0
                u = at - i if len(budgets) > 1 else 0.0
                j = min(i + 1, len(budgets) - 1)
                seen = (1 - u) * self.seen[c][i] + u * self.seen[c][j]
                blind = (1 - u) * self.blind[c][i] + u * self.blind[c][j]
                score = blind + take * np.maximum(seen - blind, 0.0)
                edge = np.vectorize(logit)(score)
                for w in range(params.wealth_max + 1):
                    out[w, level, b] = self.rating(c, value * (1 - params.wealth_loss * w)) + edge
        return np.maximum.accumulate(out, axis=1)


def win_table(battle: Battle, params: Params, foes: list) -> tuple[np.ndarray, np.ndarray]:
    """第 r 回合打弱、强对手的胜率（几种长相等概率，已经算上重来）和平均重来几次，
    形状都是 (20, 2, 财富牌, 7 级, 价值, 以前, 现在)。"""
    first = battle.player(params, params.skill * (1 - params.mask))  # 遮住的只影响第一次：输了重来就看到了
    again = battle.player(params, params.again)
    out = np.zeros((ROUNDS, 2, *first.shape))
    extra = np.zeros((ROUNDS, 2, *first.shape))
    more = params.tries - 1
    for r in range(ROUNDS):
        for pick in range(2):
            for d, theirs in foes[r][pick]:
                p = 1 / (1 + np.exp(-(first - battle.rating(d, theirs))))
                q = np.maximum(1 / (1 + np.exp(-(again - battle.rating(d, theirs)))), 1e-9)
                out[r, pick] += (1 - (1 - p) * (1 - q) ** more) / len(foes[r][pick])
                extra[r, pick] += (1 - p) * (1 - (1 - q) ** more) / q / len(foes[r][pick])
    return out, extra


def coins(params: Params, odds: list[list[float]]) -> np.ndarray:
    """带 w 张财富牌时每场拿几个金币，形状 (财富牌, 7 级, 以前, 现在)：财富牌要在商店里见过才有，
    见过几张按各级的商店概率算，带的是见过的里面给得最多的几张。"""
    count = {(kind, star): len(data.ids(kind, star)) for kind in ("character", "equipment") for star in range(1, 6)}
    out = np.zeros((params.wealth_max + 1, 7, len(OLD), len(NOW)))
    order = sorted(WEALTH, key=lambda x: -x[2])
    for level in range(7):
        for o, old in enumerate(OLD):
            for n, now in enumerate(NOW):
                have = []
                for kind, star, _ in order:
                    slots = 4 if kind == "character" else 2
                    miss = (1 - odds[level][star - 1] / count[kind, star]) ** (slots * now)
                    miss *= (1 - odds[max(0, level - 1)][star - 1] / count[kind, star]) ** (slots * old)
                    have.append(1 - miss)
                for mask in range(1 << len(order)):
                    chance = 1.0
                    for i, a in enumerate(have):
                        chance *= a if mask >> i & 1 else 1 - a
                    gold = [order[i][2] for i in range(len(order)) if mask >> i & 1]
                    for w in range(1, params.wealth_max + 1):
                        out[w, level, o, n] += chance * sum(gold[:w])
    return out


def level_states(need: list[int], step: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """（等级, 这一级里的经验）编成一个序号，经验按每回合白送的那么多一格。返回 每个序号的等级（0 起）、
    这一级里的经验、每级的起始序号、过一回合（经验加一格，够了就升）之后的序号。"""
    levels, xps, starts = [], [], []
    for level, size in enumerate([*[math.ceil(x / step) for x in need], 1]):
        starts.append(len(levels))
        levels += [level] * size
        xps += [i * step for i in range(size)]
    after = []
    for level, xp in zip(levels, xps, strict=True):
        xp += step
        while level < len(need) and xp >= need[level]:
            xp -= need[level]
            level += 1
        after.append(starts[level] + (min(xp // step, math.ceil(need[level] / step) - 1) if level < len(need) else 0))
    return np.array(levels), np.array(xps), np.array(starts), np.array(after)


@njit(cache=True)
def old_at(x: float) -> float:
    """以前看过 x 次商店在 OLD（0、4、16、64）里的位置。"""
    if x < 4.0:
        return max(0.0, x / 4.0)
    return min(3.0, 1.0 + math.log(x / 4.0) / math.log(4.0))


@njit(cache=True)
def now_at(x: float) -> float:
    """现在看过 x 次商店在 NOW（1、4、16、64）里的位置。"""
    if x <= 1.0:
        return 0.0
    return min(3.0, math.log(x) / math.log(4.0))


@njit(cache=True)
def blend(table, o: float, n: float) -> float:
    """table[以前][现在] 在 (o, n) 这个位置上的值（两个方向线性）。"""
    o0, n0 = min(2, int(o)), min(2, int(n))
    u, v = o - o0, n - n0
    return (1 - u) * ((1 - v) * table[o0, n0] + v * table[o0, n0 + 1]) + u * (
        (1 - v) * table[o0 + 1, n0] + v * table[o0 + 1, n0 + 1]
    )


@njit(parallel=True, cache=True)
def solve(
    extra,
    bother,
    spare,
    win,
    reward,
    bonus,
    coin,
    lv,
    go,
    fee,
    cost,
    refresh,
    life,
    comp,
    step,
    memory,
    fresh,
    income,
    cap,
    mode,
):
    """往前推。返回第 1 回合的 value[生命][等级经验][金币][价值][以前][现在]（回合开始、拿到这回合的钱之后）
    和每回合的 policy（前面多一维回合，编码：
    升级 × 1000000 + 价值档 × 10000 + 刷新档 × 100 + 财富牌的张数 × 2 + 选强）。"""
    rounds = win.shape[0]
    nl, ng, nb = lv.shape[0], GOLD + 1, cost.shape[0]
    old = np.array([0.0, 4.0, 16.0, 64.0])
    now = np.array([1.0, 4.0, 16.0, 64.0])
    value = np.zeros((life + 1, nl, ng, nb, 4, 4), dtype=np.float32)
    policy = np.zeros((rounds, life + 1, nl, ng, nb, 4, 4), dtype=np.int32)
    for r in range(rounds - 1, -1, -1):
        later = value
        value = np.zeros((life + 1, nl, ng, nb, 4, 4), dtype=np.float32)
        # 打完之后的值：after[生命][等级经验][剩的金币][价值][以前][现在]，和选了哪个
        after = np.zeros((life + 1, nl, ng, nb, 4, 4), dtype=np.float32)
        chosen = np.zeros((life + 1, nl, ng, nb, 4, 4), dtype=np.int8)
        for s in prange(nl):
            level = lv[s]
            s2 = step[s]
            for h in range(1, life + 1):
                for g in range(ng):
                    for b in range(nb):
                        for o in range(4):
                            o2 = old_at(old[o] * memory)
                            for n in range(4):
                                n2 = now_at(now[n] * memory + fresh)
                                best, pick = -1e9, 0
                                for kc in range(2 * win.shape[2]):
                                    k, c = kc % 2, kc // 2  # 选弱还是强、带几张财富牌
                                    if mode == 3 and k == 1 or mode == 4 and k == 0:
                                        continue
                                    if mode == 5 and r < 13 and c < win.shape[2] - 1:
                                        continue
                                    p = win[r, k, c, level, b, o, n]
                                    total = -bother * extra[r, k, c, level, b, o, n]
                                    for won in range(2):
                                        chance = p if won else 1.0 - p
                                        if chance <= 0.0:
                                            continue
                                        h2 = h if won else h - 1
                                        if r == rounds - 1:
                                            total += chance * (1.0 + spare * h if won else 0.0)
                                            continue
                                        if h2 == 0:
                                            continue
                                        gain = (reward[r, k] if won else comp) + bonus[r + 1] + coin[c, level, o, n]
                                        kept = g + gain
                                        gold = kept + income + min(cap, float(int(kept) // 10))
                                        g0 = min(ng - 1, int(gold))
                                        g1 = min(ng - 1, g0 + 1)
                                        u = gold - int(gold)
                                        total += chance * (
                                            (1 - u) * blend(later[h2, s2, g0, b], o2, n2)
                                            + u * blend(later[h2, s2, g1, b], o2, n2)
                                        )
                                    if total > best + 1e-9:
                                        best, pick = total, kc
                                after[h, s, g, b, o, n] = best
                                chosen[h, s, g, b, o, n] = pick
        for s in prange(nl):
            for h in range(1, life + 1):
                for g in range(ng):
                    floor = 0
                    if mode == 1:
                        floor = min(30, (g // 10) * 10)
                    for b in range(nb):
                        for o in range(4):
                            for n in range(4):
                                best, code = -1e9, 0
                                for up in range(2):
                                    paid, s1 = fee[s, up], go[s, up]
                                    if paid > g:
                                        break
                                    if mode == 6 and up == 0 and fee[s, 1] <= g:
                                        continue
                                    for b1 in range(b, nb):
                                        spent = paid + cost[b1, b]
                                        if spent > g:
                                            break
                                        for x in range(refresh.shape[0]):
                                            left = g - spent - refresh[x]
                                            if left < floor or left < 0:
                                                break
                                            if mode == 2 and left >= 10 and x < refresh.shape[0] - 1:
                                                continue
                                            # 升了级：现在的并进以前的，现在的从这回合刷的算起
                                            o1 = old_at(old[o] + now[n]) if up else float(o)
                                            n1 = now_at(float(refresh[x])) if up else now_at(now[n] + refresh[x])
                                            q = blend(after[h, s1, left, b1], o1, n1)
                                            if q > best + 1e-9:
                                                best = q
                                                near = chosen[h, s1, left, b1, int(o1 + 0.5), int(n1 + 0.5)]
                                                code = up * 1000000 + b1 * 10000 + x * 100 + near
                                if best < -1e8:  # 这种打法下没有合法的选择（比如要求花光却花不掉）：什么都不做
                                    best = after[h, s, g, b, o, n]
                                    code = b * 10000 + chosen[h, s, g, b, o, n]
                                value[h, s, g, b, o, n] = best
                                policy[r, h, s, g, b, o, n] = code
    return value, policy


@njit(cache=True)
def forward(
    policy,
    values,
    extra,
    win,
    reward,
    bonus,
    coin,
    lv,
    go,
    fee,
    cost,
    refresh,
    life,
    comp,
    step,
    memory,
    fresh,
    income,
    cap,
    slip,
    gold0,
):
    """按 policy 往后推一遍分布（每回合有 slip 的概率什么都不做）。返回每回合的统计（列见 STATS）、通关的概率、
    通关时各价值档的概率、每回合各生命的概率、每回合各等级的概率。"""
    rounds = policy.shape[0]
    nl, ng, nb = policy.shape[2], policy.shape[3], policy.shape[4]
    old = np.array([0.0, 4.0, 16.0, 64.0])
    now = np.array([1.0, 4.0, 16.0, 64.0])
    stats = np.zeros((rounds, 17))
    lives = np.zeros((rounds + 1, life + 1))
    levels = np.zeros((rounds, 7))
    final = np.zeros(nb)
    dist = np.zeros((life + 1, nl, ng, nb, 4, 4))
    dist[life, 0, gold0, 0, 0, 0] = 1.0
    cleared = 0.0
    for r in range(rounds):
        nxt = np.zeros((life + 1, nl, ng, nb, 4, 4))
        for h in range(1, life + 1):
            for s in range(nl):
                for g in range(ng):
                    for b in range(nb):
                        for o in range(4):
                            for n in range(4):
                                whole = dist[h, s, g, b, o, n]
                                if whole <= 0.0:
                                    continue
                                for lazy in range(2):
                                    mass = whole * (slip if lazy else 1.0 - slip)
                                    if mass <= 0.0:
                                        continue
                                    code = b * 10000 if lazy else policy[r, h, s, g, b, o, n]
                                    up, b1, x = code // 1000000, code // 10000 % 100, code // 100 % 100
                                    k, c = code % 2, code % 100 // 2
                                    paid, s1 = fee[s, up], go[s, up]
                                    left = g - paid - cost[b1, b] - refresh[x]
                                    o1 = old_at(old[o] + now[n]) if up else float(o)
                                    n1 = now_at(float(refresh[x])) if up else now_at(now[n] + refresh[x])
                                    level = lv[s1]
                                    s2 = step[s1]
                                    stats[r, 0] += mass
                                    stats[r, 4] += mass * g
                                    stats[r, 5] += mass * left
                                    stats[r, 6] += mass * (level + 1)
                                    stats[r, 7] += mass * values[b1]
                                    stats[r, 10] += mass * refresh[x]
                                    stats[r, 11] += mass * up
                                    stats[r, 14] += mass * paid
                                    stats[r, 15] += mass * cost[b1, b]
                                    lives[r, h] += mass
                                    levels[r, level] += mass
                                    oa, na = min(2, int(o1)), min(2, int(n1))
                                    for corner in range(4):
                                        oc, nc = oa + corner // 2, na + corner % 2
                                        part = mass * ((o1 - oa) if corner // 2 else 1 - (o1 - oa))
                                        part *= (n1 - na) if corner % 2 else 1 - (n1 - na)
                                        if part <= 0.0:
                                            continue
                                        p = win[r, k, c, level, b1, oc, nc]
                                        earn = coin[c, level, oc, nc]
                                        stats[r, 1] += part * p
                                        stats[r, 2] += part * k
                                        stats[r, 3] += part * (1 - p)
                                        stats[r, 8] += part * old[oc]
                                        stats[r, 9] += part * c
                                        stats[r, 12] += part * now[nc]
                                        stats[r, 13] += part * earn
                                        stats[r, 16] += part * extra[r, k, c, level, b1, oc, nc]
                                        if r == rounds - 1:
                                            cleared += part * p
                                            final[b1] += part * p
                                            continue
                                        o2 = old_at(old[oc] * memory)
                                        n2 = now_at(now[nc] * memory + fresh)
                                        ob, nb2 = min(2, int(o2)), min(2, int(n2))
                                        for won in range(2):
                                            chance = p if won else 1.0 - p
                                            h2 = h if won else h - 1
                                            if chance <= 0.0 or h2 == 0:
                                                continue
                                            kept = left + (reward[r, k] if won else comp) + bonus[r + 1] + earn
                                            gold = kept + income + min(cap, float(int(kept) // 10))
                                            g0 = min(ng - 1, int(gold))
                                            g1 = min(ng - 1, g0 + 1)
                                            u = gold - int(gold)
                                            for spot in range(8):
                                                gi = g1 if spot // 4 else g0
                                                z = part * chance * (u if spot // 4 else 1 - u)
                                                z *= (o2 - ob) if spot // 2 % 2 else 1 - (o2 - ob)
                                                z *= (n2 - nb2) if spot % 2 else 1 - (n2 - nb2)
                                                if z > 0.0:
                                                    nxt[h2, s2, gi, b1, ob + spot // 2 % 2, nb2 + spot % 2] += z
        dist = nxt
    for h in range(life + 1):
        lives[rounds, h] = dist[h].sum()
    return stats, cleared, final, lives, levels


STATS = {"reach": 0, "win": 1, "strong": 2, "lose": 3, "gold": 4, "left": 5, "level": 6, "value": 7, "old": 8,
         "cards": 9, "refresh": 10, "ups": 11, "now": 12, "wealth": 13, "xp": 14, "bought": 15,
         "retry": 16}  # fmt: skip
"""forward 的统计的列：到这回合的概率、赢的、选强的、输的、回合开始的金币、打之前剩的金币、等级、价值、以前看过的商店、
带的财富牌、刷新花的、升级的次数、现在看过的商店、财富给的金币、升级花的、买牌花的"""


def run(battle: Battle, params: Params, mode: str = "best") -> dict:
    economy = json.loads((DATA.parents[1] / "data" / "economy.json").read_text())
    foes = params.opponents(battle)
    win, extra = win_table(battle, params, foes)
    coin = coins(params, economy["odds"])
    reward = np.array([[params.weak_pack(r), params.strong_pack(r)] for r in range(1, ROUNDS + 1)])
    bonus = np.zeros(ROUNDS + 1)
    for at, quality in zip(TALENT_ROUNDS, params.order, strict=True):
        bonus[at - 1] = params.talent_gold[quality - 1]
    need = list(params.xp)
    lv, xp, start, step = level_states(need, params.free)
    # 不升、升一级：到哪个序号、花多少（满级的升不了，记成花不起）
    go = np.array([[i, start[lv[i] + 1] if lv[i] < len(need) else i] for i in range(len(lv))])
    fee = np.array([[0, need[lv[i]] - xp[i] if lv[i] < len(need) else 10**6] for i in range(len(lv))])
    cost = np.array([[max(0, round((hi - lo) * params.price)) for lo in VALUES] for hi in VALUES])
    args = (
        win, reward * params.packs, bonus, coin, lv, go, fee, cost, REFRESH, params.life, params.comp, step,
        params.memory, float(params.shops), float(params.income), float(params.interest),
    )  # fmt: skip
    _, policy = solve(extra, params.bother, params.spare, *args, MODES[mode])
    stats, cleared, final, lives, levels = forward(
        policy, VALUES.astype(np.float64), extra, *args, params.slip, economy["start_gold"]
    )
    return {"foes": foes, "stats": stats, "cleared": cleared, "final": final, "lives": lives, "levels": levels}


def report(result: dict, title: str, battle: Battle) -> None:
    stats, foes, lives = result["stats"], result["foes"], result["lives"]
    names = {c: f"{slots}人{star}★" for (slots, star), c in battle.config.items()}
    reach = np.maximum(stats[:, 0], 1e-12)
    print(f"\n== {title}：通关 {result['cleared']:.1%} ==")
    print(
        "回合 | 到这 胜率 重来 选强 财富牌 给 | 金币 剩 升级 买牌 刷新 | 等级 价值 以前 现在 | 生命 | "
        "弱对手的几种长相 ‖ 强"
    )
    for r in range(ROUNDS):
        row = stats[r] / reach[r]
        life = sum(h * lives[r, h] for h in range(lives.shape[1])) / reach[r]
        weak = "、".join(f"{names[d]} {v:.0f}" for d, v in foes[r][0])
        print(
            f"{r + 1:3d} | {stats[r, 0]:4.0%} {row[1]:4.0%} {row[16]:3.1f} {row[2]:4.0%} {row[9]:4.1f} "
            f"{row[13]:3.1f} | "
            f"{row[4]:5.1f} {row[5]:5.1f} {row[14]:4.1f} {row[15]:4.1f} {row[10]:4.1f} | {row[6]:3.1f} {row[7]:4.0f} "
            f"{row[8]:4.0f} {row[12]:4.0f} | {life:3.1f} | {weak} ‖ {foes[r][1][0][1]:.0f}"
        )
    final = result["final"] / max(result["cleared"], 1e-12)
    print("通关时的价值：" + "，".join(f"{VALUES[b]}：{final[b]:.0%}" for b in range(len(VALUES)) if final[b] >= 0.005))


def metrics(result: dict) -> dict:
    """一组指标：通关；前中后期各掉几条命、每场的胜率；到最后一关的概率；几回合到 5、6、7 级、每一级待几个回合；
    各段选强的比例；每回合的价值、剩的金币、刷新花的；第 4–13 回合每回合靠财富拿几个金币；
    第 6–14 回合一共花在升级、买牌、刷新上的金币。"""
    stats, lives, levels = result["stats"], result["lives"], result["levels"]
    reach = np.maximum(stats[:, 0], 1e-12)
    life = [sum(h * lives[r, h] for h in range(lives.shape[1])) / max(lives[r].sum(), 1e-12) for r in range(ROUNDS + 1)]
    level = stats[:, 6] / reach
    strong = stats[:, 2] / reach
    win = stats[:, 1] / reach

    def per(col: str) -> list[float]:
        return [float(x) for x in stats[:, STATS[col]] / reach]

    return {
        "clear": float(result["cleared"]),
        "lost": [life[0] - life[5], life[5] - life[14], life[14] - life[19]],
        "win": [float(win[:5].mean()), float(win[5:14].mean()), float(win[14:19].mean()), float(win[19])],
        "reach": float(stats[19, 0]),
        "level": [next((r + 1 for r in range(ROUNDS) if level[r] >= x - 0.5), 0) for x in (5, 6, 7)],
        "stay": [float(x) for x in (levels / reach[:, None]).sum(axis=0)],
        "strong": [
            float(x) for x in (strong[:5].mean(), strong[5:14].mean(), strong[14:17].mean(), strong[17:].mean())
        ],
        "value": per("value"),
        "left": per("left"),
        "refresh": per("refresh"),
        "wealth": float(np.mean(per("wealth")[3:13])),
        "spend": [float(sum(per(col)[5:14])) for col in ("xp", "bought", "refresh")],
        "retry": [float(sum(per("retry")[a:b])) for a, b in ((0, 5), (5, 14), (14, 20))],
        "foes": [[float(x[0][0][1]), float(x[1][0][1])] for x in result["foes"]],
    }


def summary(result: dict) -> str:
    m = metrics(result)
    return (
        f"通关 {m['clear']:4.0%} | 掉命 1–5 {m['lost'][0]:.1f}、6–14 {m['lost'][1]:.1f}、15–19 {m['lost'][2]:.1f} | "
        f"胜率 6–14 {m['win'][1]:4.0%}、15–19 {m['win'][2]:4.0%}、第 20 {m['win'][3]:4.0%}、到这 {m['reach']:4.0%} | "
        f"5/6/7 级 第 {'/'.join(str(x) for x in m['level'])} 回合，各级待 {'/'.join(f'{x:.0f}' for x in m['stay'])} | "
        f"选强 {'/'.join(f'{x:.0%}' for x in m['strong'])} | 第 19 回合价值 {m['value'][18]:3.0f} | "
        f"财富 {m['wealth']:.1f} | "
        f"第 6–14 回合花：升级 {m['spend'][0]:.0f}、买牌 {m['spend'][1]:.0f}、刷新 {m['spend'][2]:.0f} | "
        f"重来 {'/'.join(f'{x:.1f}' for x in m['retry'])} 次"
    )


def build(changes: dict) -> Params:
    fixed = {}
    for key, value in changes.items():
        if isinstance(value, dict):
            value = {int(r): x for r, x in value.items()}
        fixed[key] = tuple(value) if isinstance(value, list) else value
    return replace(Params(), **fixed)


_battle: Battle | None = None


def _start(tiers: Path, threads: int) -> None:
    global _battle
    numba.set_num_threads(threads)
    _battle = Battle(tiers)


def _one(job: tuple[dict, str]) -> dict:
    changes, mode = job
    assert _battle is not None
    return {"set": changes, "mode": mode, **metrics(run(_battle, build(changes), mode))}


def scan(tiers: Path, grid: Path, out: Path, modes: list[str], workers: int, threads: int) -> None:
    """grid 是一个 JSON：{参数名: [候选值, …]}，全部组合都跑一遍，每个组合每种打法一行，写到 out（jsonl）。"""
    space = json.loads(grid.read_text())
    keys = list(space)
    combos = itertools.product(*space.values())
    jobs = [(dict(zip(keys, combo, strict=True)), mode) for combo in combos for mode in modes]
    print(f"{len(jobs)} 组", file=sys.stderr, flush=True)
    with ProcessPoolExecutor(workers, initializer=_start, initargs=(tiers, threads)) as pool, out.open("w") as file:
        for i, row in enumerate(pool.map(_one, jobs)):
            file.write(json.dumps(row, ensure_ascii=False) + "\n")
            file.flush()
            if i % 20 == 0:
                print(f"{i + 1}/{len(jobs)}", file=sys.stderr, flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--tiers", type=Path, default=OUT)
    parser.add_argument("--modes", default="best")
    parser.add_argument("--set", nargs="*", default=[], help="改参数，如 life=4 retry=1.3 xp=[5,10,25,30,60,90]")
    parser.add_argument("--scan", type=Path, help="按这个 JSON 里的候选值全部组合跑一遍")
    parser.add_argument("--out", type=Path, help="scan 的结果写到哪（jsonl）")
    parser.add_argument("--workers", type=int, default=2)
    parser.add_argument("--threads", type=int, default=4)
    args = parser.parse_args()
    if args.scan:
        scan(args.tiers, args.scan, args.out, args.modes.split(","), args.workers, args.threads)
        return
    params = build({key: json.loads(text) for key, text in (item.split("=") for item in args.set)})
    numba.set_num_threads(args.threads)
    battle = Battle(args.tiers)
    for mode in args.modes.split(","):
        result = run(battle, params, mode)
        report(result, mode, battle)
        print(summary(result))


if __name__ == "__main__":
    main()
