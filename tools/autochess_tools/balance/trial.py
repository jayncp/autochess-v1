"""按真实的规则打一局（docs/plans/opponent-model.md 3.4，试验）：真的抽商店、真的买牌和觉醒、真的打（Rust 版结算）。
对手按"强度分"从对手池里抽：池里有第一层各档的均衡阵容，和机器人自己打出来的阵容（凑出来的）；
每回合弱、强对手要多强写在曲线文件里，曲线按参照机器人的首次胜率来定（fit）。

路线：saver（攒钱：留 30 吃利息，攒够了一次升级、刷一波，多打弱的）、power（战力：留 10，小步花钱，能打强的就打强的）、
plain（随便打：按星级买牌、不看搭配、不带财富牌，当下限）。

重来照游戏的规则：回到选定对手那一刻，商店的随机数不变，把这回合的备战重做一遍。

用法（在 tools/ 下）：
  uv run --group balance python -m autochess_tools.balance.trial pool [对局.jsonl …]
  uv run --group balance python -m autochess_tools.balance.trial fit [对局.jsonl …] --curve 旧 --out 新
  uv run --group balance python -m autochess_tools.balance.trial run --runs 200 --curve 曲线 --set 名=值 …
  uv run --group balance python -m autochess_tools.balance.trial export [--rounds]
"""

import argparse
import json
import random
import sys
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

from autochess_tools import data
from autochess_tools.awaken import TEMPLATES
from autochess_tools.balance import DATA
from autochess_tools.balance.gold import GoldCards
from autochess_tools.balance.meta import Lineup, to_array
from autochess_tools.balance.pacing import ROUNDS, TALENT_ROUNDS, Battle, Params, build
from autochess_tools.balance.tiers import CHANGES, EQUIP, OUT, mixes

ROUTES = ("saver", "power", "plain")
PACKS = {
    "weak": {3: ("c", 1), 6: ("c", 2), 9: ("ce", 2), 14: ("c", 3), 20: ("c", 4)},
    "strong": {2: ("c", 2), 3: ("c", 2), 6: ("ce", 2), 9: ("c", 3), 12: ("c", 4), 14: ("c", 4), 20: ("c", 5)},
}
"""赢了给的卡包：到第几回合为止、给角色（c）还是角色或装备（ce）、几星。和第二层折的价值大致一样"""
STRONG_GOLD = {2: 1, 3: 1, 6: 2, 9: 3, 12: 4, 14: 5, 17: 8, 20: 6}
KEEP = {"saver": 30, "power": 10, "plain": 10}
"""升级之后手里还剩这么多才升（不到就接着攒）"""
FLOOR = {"saver": 20, "power": 10}
"""升了级那一回合顺手刷一波，刷到剩这么多"""
DARE = {"saver": 0.8, "power": 0.5, "plain": 0.6}
"""对强对手估计的得分到这么多才选强的"""
NEED = 0.65
RICH = 0.85
"""对这一回合的对手估计的得分到这么多，才把财富牌换上去"""
"""不知道对手是谁时，对这一回合的对手估计的得分不到这么多就算有压力：升级、刷新"""
EPS = 0.01
SHARE = (0.8, 0.4)
"""弱、强对手里凑出来的阵容占多少（池里有的话）"""
TARGET = {
    "weak": {1: 0.95, 3: 0.95, 4: 0.85, 9: 0.70, 15: 0.70, 16: 0.72, 19: 0.72, 20: 0.70},
    "strong": {1: 0.75, 3: 0.75, 4: 0.55, 9: 0.45, 10: 0.55, 19: 0.55, 20: 0.35},
}
"""曲线的目标：弱对手看攒钱型、战力型第一次打的胜率的平均，强对手看战力型的"""
ADVENTURE = DATA / "adventure"
"""定下来的对手池和曲线（进 git；游戏的对手库从这里导出）"""
ELITE = (6, 10, 14, 16)
"""事件的下一回合：可以打精英"""
PANEL = 30
"""量强度分的尺子：每一档权重最大的这么多套"""


def upto(table: dict, r: int):
    return next(v for k, v in sorted(table.items()) if r <= k)


def lerp(anchors: dict[int, float], r: int) -> float:
    keys = sorted(anchors)
    lo = max(k for k in keys if k <= r)
    hi = min(k for k in keys if k >= r)
    return anchors[lo] if lo == hi else anchors[lo] + (anchors[hi] - anchors[lo]) * (r - lo) / (hi - lo)


class Ruler:
    """强度分：一套阵容对第一层每一档各打一遍，找一个分，让"按分差算的胜率"加起来等于实际的得分。"""

    def __init__(self, tiers: Path) -> None:
        self.cards = GoldCards(TEMPLATES, economy=True)
        self.battle = Battle(tiers)
        self.tiers = mixes(tiers)
        panel, weights, score = [], [], []
        for tier in self.tiers:
            top = np.argsort(-np.asarray(tier["weights"], dtype=float))[:PANEL]
            w = np.asarray(tier["weights"], dtype=float)[top]
            panel += [tier["lineups"][i] for i in top]
            weights.append(w / w.sum())
            score.append(self.battle.rating(self.battle.config[(tier["slots"], tier["star"])], tier["budget"]))
        self.panel = to_array(panel)
        self.weights = weights
        self.score = np.array(score)

    def rate(self, lineups: list[Lineup]) -> np.ndarray:
        out = []
        for at in range(0, len(lineups), 1000):
            table = np.asarray(self.cards.engine.cross(to_array(lineups[at : at + 1000]), self.panel))
            wins, k = [], 0
            for w in self.weights:
                wins.append(table[:, k : k + len(w)] @ w)
                k += len(w)
            total = np.sum(wins, axis=0)
            lo = np.full(len(total), self.score.min() - 8)
            hi = np.full(len(total), self.score.max() + 8)
            for _ in range(40):
                mid = (lo + hi) / 2
                guess = (1 / (1 + np.exp(self.score[None, :] - mid[:, None]))).sum(axis=1)
                lo, hi = np.where(guess < total, mid, lo), np.where(guess < total, hi, mid)
            out.append((lo + hi) / 2)
        return np.concatenate(out) if out else np.zeros(0)

    def value(self, lineup: Lineup) -> float:
        return worth(self.cards, lineup)


def worth(cards: GoldCards, lineup: Lineup) -> float:
    """阵容的价值：角色的星级之和（觉醒的算 3 倍）加装备的星级之和乘 EQUIP。"""
    return sum(
        cards.star[c] * (3 if cards.awake(c) else 1) + (cards.star[e] * EQUIP if e >= 0 else 0) for c, e in lineup
    )


class World:
    """一个进程里共用的东西：卡牌、对手池、每回合的对手要多强。"""

    def __init__(
        self,
        tiers: Path,
        params: Params,
        pool: Path,
        curve: Path,
        share: tuple[float, float] = SHARE,
        bonus: float = 1.0,
    ) -> None:
        self.params = params
        self.share = share
        self.bonus = bonus  # 强对手给的金币乘多少
        self.harder = 0.0  # 第 4 回合起对手的强度分整体加多少（难度）
        self.elite = 0  # 精英是往后几回合的强对手（0 是没有精英）
        self.elite_plus = 0.0  # 给了就不按"往后几回合"：精英是这一回合的强对手的强度分加这么多
        self.elite_take = False  # 真的打精英（不然只是试打一遍、记下来）
        self.choose = 1  # 卡包是几张里选一张
        self.gear = False  # 装备也按原价卖（不然卖 1）
        self.mix = 0.0  # 2★、4★ 的卡包有这么多换成种族包、装备包
        self.prize = 0.0  # 精英的金币：0 是固定 10 个，不然是这一回合强对手的金币加这么多
        self.economy = json.loads((DATA.parents[1] / "data" / "economy.json").read_text())
        self.cards = GoldCards(TEMPLATES, economy=True)
        cards = self.cards
        found = json.loads(pool.read_text())
        self.curve = json.loads(curve.read_text())
        names = found.get("source") or [KINDS[k] for k in found["kind"]]
        self.source = {tuple(tuple(u) for u in x): name for x, name in zip(found["lineups"], names, strict=True)}
        """池里每套阵容的来源（原有的均衡阵容、对局里的、变异的、各个主题）"""
        self.kinds = []  # 均衡的、凑出来的：各自按强度分排好的（分, 阵容, 出自第几回合）
        for kind in (0, 1):
            rows = sorted(
                (s, i) for i, (s, k) in enumerate(zip(found["rating"], found["kind"], strict=True)) if k == kind
            )
            self.kinds.append((
                np.array([s for s, _ in rows]),
                [tuple(tuple(u) for u in found["lineups"][i]) for _, i in rows],
            ))  # fmt: skip
        self.chars = {k: [c for c in range(len(cards.ids)) if self.plain(c, "character", k)] for k in range(1, 6)}
        self.equips = {k: [c for c in range(len(cards.ids)) if self.plain(c, "equipment", k)] for k in range(1, 6)}
        self.coin = {c for c in range(len(cards.ids)) if cards.base[c] == c and data.economy(cards.ids[c])}

    def plain(self, c: int, kind: str, star: int) -> bool:
        cards = self.cards
        return cards.base[c] == c and cards.kind[c] == kind and cards.star[c] == star

    def foe(self, rng: random.Random, r: int, pick: int) -> Lineup:
        return self.draw(rng, r, pick)[0]

    def draw(self, rng: random.Random, r: int, pick: int, plus: float = 0.0) -> tuple[Lineup, int]:
        """第 r 回合（1 起）弱（0）或强（1）的一个对手，和它是哪一类（0 均衡的、1 凑出来的）：
        强度分离曲线最近的那一批里抽一个。"""
        want = self.curve["strong" if pick else "weak"][r - 1] + (self.harder if r >= 4 else 0) + plus
        kind = int(rng.random() < self.share[pick] and len(self.kinds[1][0]) > 0)
        scores, lineups = self.kinds[kind]
        width = 0.15
        while True:
            lo, hi = np.searchsorted(scores, [want - width, want + width])
            if hi - lo >= 6 or width > 50:
                break
            width *= 2
        if hi - lo < 1:
            lo, hi = (0, 1) if want < scores[0] else (len(scores) - 1, len(scores))
        return lineups[rng.randrange(lo, hi)], kind


class Player:
    def __init__(self, world: World, route: str, tries: int, seed: int) -> None:
        self.world, self.route, self.tries = world, route, tries
        self.rng = random.Random(seed)
        self.deck = random.Random(seed + 10**6)  # 商店：重来时一起退回去
        self.gold = world.economy["start_gold"]
        self.level, self.xp, self.life = 1, 0, world.params.life
        self.chars: Counter[int] = Counter()
        self.equips: Counter[int] = Counter()
        self.since: dict[int, int] = {}  # 每种角色从第几回合起一直在手里
        self.round = 1
        self.rolls = 0
        self.main: Lineup = ()
        self.base = 0.0  # 主力阵容对眼下这批对手的得分
        self.rivals = to_array([])
        self.weights = np.zeros(0)
        self.log: list[dict] = []

    # —— 牌 ——
    def value(self, lineup: Lineup) -> float:
        return worth(self.world.cards, lineup)

    def owns(self, lineup: Lineup) -> bool:
        cards = self.world.cards
        need: Counter[int] = Counter()
        gear: Counter[int] = Counter()
        for c, e in lineup:
            need[cards.base[c]] += 3 if cards.awake(c) else 1
            if e >= 0:
                gear[e] += 1
        return all(self.chars[c] >= n for c, n in need.items()) and all(self.equips[e] >= n for e, n in gear.items())

    def options(self) -> list[int]:
        """手里能上场的角色：每种一张原卡，够 3 张的再加觉醒的。"""
        cards = self.world.cards
        return sorted(self.chars) + sorted(
            cards.twin[c] for c, n in self.chars.items() if n >= 3 and cards.twin[c] >= 0
        )

    def slots(self) -> int:
        return self.world.economy["slots"][self.level - 1]

    def score(self, lineups: list[Lineup]) -> np.ndarray:
        """对眼下这批对手的得分；一样时价值高的略好（全输、全赢时也分得出好坏）。"""
        table = np.asarray(self.world.cards.engine.cross(to_array(lineups), self.rivals)) @ self.weights
        return table + np.array([self.value(x) for x in lineups]) * 1e-5

    def greedy(self) -> Lineup:
        """一个稳妥的起点：手里最值钱的几张（能觉醒的用觉醒的），配上最好的装备。"""
        cards = self.world.cards
        worth = sorted(self.options(), key=lambda c: -cards.star[c] * (3 if cards.awake(c) else 1))
        gear = sorted(self.equips.elements(), key=lambda e: -cards.star[e])
        units: list[tuple[int, int]] = []
        for c in worth:
            trial = (*units, (c, gear[len(units)] if len(units) < len(gear) else -1))
            if len(units) < self.slots() and self.owns(trial):
                units = list(trial)
        return tuple(units)

    def near(self, lineup: Lineup) -> list[Lineup]:
        """改一步能到的阵容：换两个位置、换上手里的一张角色、加一张、换装备。只留手里的牌摆得出的。"""
        rng, n = self.rng, len(lineup)
        units = list(lineup)
        out: list[Lineup] = []
        for i in range(n):
            for j in range(i + 1, n):
                swap = units.copy()
                swap[i], swap[j] = swap[j], swap[i]
                out.append(tuple(swap))
                gear = units.copy()
                gear[i], gear[j] = (units[i][0], units[j][1]), (units[j][0], units[i][1])
                out.append(tuple(gear))
        options = self.options()
        for c in rng.sample(options, min(len(options), 10)):
            i = rng.randrange(n) if n else 0
            if n:
                out.append((*units[:i], (c, units[i][1]), *units[i + 1 :]))
            if n < self.slots():
                out.append((*units[:i], (c, -1), *units[i:]))
        for e in rng.sample(sorted(self.equips), min(len(self.equips), 6)):
            if n:
                i = rng.randrange(n)
                out.append((*units[:i], (units[i][0], e), *units[i + 1 :]))
        return [x for x in dict.fromkeys(out) if x != lineup and self.owns(x)]

    def best(self, start: Lineup | None = None, steps: int = 12) -> Lineup:
        """手里的牌摆得出的、对眼下这批对手最好的阵容：从 start（没给或者摆不出了就从稳妥的起点）出发，
        每步挑改一步里最好的，改 steps 步。"""
        lineup = start if start and self.owns(start) and len(start) <= self.slots() else self.greedy()
        if not lineup:
            return ()
        score = float(self.score([lineup])[0])
        for _ in range(steps):
            around = self.near(lineup)
            if not around:
                break
            values = self.score(around)
            k = int(values.argmax())
            if values[k] <= score + 1e-9:
                break
            lineup, score = around[k], float(values[k])
        return lineup

    def settle(self, steps: int = 3) -> None:
        self.main = self.best(self.main, steps)
        self.base = float(self.score([self.main])[0]) if self.main else 0.0

    def fits(self, card: int) -> float:
        """手里多这一张（角色或装备）时，主力阵容改一步最多能好多少。"""
        cards, units, n = self.world.cards, list(self.main), len(self.main)
        store = self.chars if cards.kind[card] == "character" else self.equips
        store[card] += 1
        if cards.kind[card] == "character":
            forms = [card] + ([cards.twin[card]] if store[card] >= 3 and cards.twin[card] >= 0 else [])
            around = [(*units[:i], (c, units[i][1]), *units[i + 1 :]) for c in forms for i in range(n)]
            if n < self.slots():
                around += [(*units, (c, -1)) for c in forms] + [((c, -1), *units) for c in forms]
        else:
            around = [(*units[:i], (units[i][0], card), *units[i + 1 :]) for i in range(n)]
        around = [x for x in around if self.owns(x)]
        gain = float(self.score(around).max()) - self.base if around else 0.0
        store[card] -= 1
        if not store[card]:
            del store[card]
        return gain

    def gift(self, kind: str, star: int) -> None:
        """开一个卡包。world.choose 是 1：随机给一张；更多：几张里选一张（游戏里的卡包，角色和装备都有）。"""
        world, cards, rng = self.world, self.world.cards, self.rng
        if world.choose > 1:
            self.settle()
            if star in (2, 4) and rng.random() < world.mix:
                # 掺的包：种族包或者装备包，星级在上下一星里随机（平均还是这一档）
                store = world.chars if rng.random() < 0.5 else world.equips
                cands = [rng.choice(store[star + rng.randint(-1, 1)]) for _ in range(world.choose)]
            else:
                cands = rng.sample(world.chars[star] + world.equips[star], world.choose)

            def worth(c: int) -> int:
                return cards.star[c] if world.gear or cards.kind[c] == "character" else 1

            # 能让阵容变好的优先；不然要卖得多的，手里已经有的更好
            card = max(cands, key=lambda c: (self.fits(c), worth(c), self.chars[c]))
        elif kind == "ce" and rng.random() < 0.5:
            card = rng.choice(world.equips[star])
        else:
            card = rng.choice(world.chars[star])
        if cards.kind[card] == "character":
            self.chars[card] += 1
            self.since.setdefault(card, self.round)
        else:
            self.equips[card] += 1

    # —— 买卖 ——
    def spare(self) -> Counter[int]:
        """不在主力阵容里的角色。"""
        cards = self.world.cards
        left = Counter(self.chars)
        for c, _ in self.main:
            left[cards.base[c]] -= 3 if cards.awake(c) else 1
        return +left

    def fund(self, need: int, below: int = 6) -> bool:
        """卖手里用不上的角色（原价）凑够 need 个金币：先卖单张的、星级低的，只卖星级低于 below 的。凑不够就不卖。"""
        cards = self.world.cards
        spare = self.spare()
        order = sorted((c for c in spare if cards.star[c] < below), key=lambda c: (spare[c] >= 2, cards.star[c]))
        plan: list[int] = []
        total = self.gold
        for c in order:
            for _ in range(spare[c]):
                if total >= need:
                    break
                plan.append(c)
                total += cards.star[c]
        if total < need:
            return False
        for c in plan:
            self.gold += cards.star[c]
            self.chars[c] -= 1
            if not self.chars[c]:
                del self.chars[c]
                self.since.pop(c, None)
        return True

    def tidy(self) -> None:
        """手里留着：主力阵容、场上的牌多出来的几张（凑觉醒用）、另外最值钱的两种对子和 3 张单张；
        别的角色原价卖。装备多出 2 件以上的卖 1。"""
        cards = self.world.cards
        spare = self.spare()
        on = {cards.base[c] for c, _ in self.main}
        off = [c for c in spare if c not in on and c not in self.world.coin]
        pairs = sorted((c for c in off if spare[c] >= 2), key=lambda c: -cards.star[c])
        singles = sorted((c for c in off if spare[c] < 2), key=lambda c: -cards.star[c])
        for c in pairs[2:] + singles[3:]:
            self.gold += spare[c] * cards.star[c]
            self.chars[c] -= spare[c]
            if not self.chars[c]:
                del self.chars[c]
                self.since.pop(c, None)
        gear = Counter(e for _, e in self.main if e >= 0)
        extra = sum(self.equips.values()) - sum(gear.values())
        for e in sorted(self.equips, key=lambda x: cards.star[x]):
            while extra > 2 and self.equips[e] > gear[e]:
                self.equips[e] -= 1
                self.gold += cards.star[e] if self.world.gear else 1
                extra -= 1
        self.equips = +self.equips

    def shop(self, calm: bool) -> None:
        """看一次商店。角色能原价卖，所以有用的都先买下：凑对子和觉醒的、放进阵容能变好的、压力不大时的财富牌。
        装备放上去能变好才买。plain 路线只看星级：手里有的、比场上最弱的星级高的。"""
        world, cards, deck = self.world, self.world.cards, self.deck
        odds = world.economy["odds"][self.level - 1]
        stars = deck.choices(range(1, 6), odds, k=6)
        offers = [deck.choice(world.chars[k]) for k in stars[:4]] + [deck.choice(world.equips[k]) for k in stars[4:]]
        for c in sorted(offers, key=lambda x: -cards.star[x]):
            star = cards.star[c]
            fielded = sorted(cards.star[x] for x, _ in self.main)
            low = fielded[0] if len(fielded) >= self.slots() else 0
            role = cards.kind[c] == "character"
            if self.route == "plain":
                gain = 0.0
                if role:
                    want = self.chars[c] > 0 or star > low
                else:
                    want = sum(self.equips.values()) < self.slots() or star > min(
                        (cards.star[e] for e in self.equips), default=0
                    )
            else:
                gain = self.fits(c)
                # 凑觉醒：只凑场上的牌，和不比场上最好的差的牌（别的对子不追，钱压在手里没用）
                on = any(cards.base[x] == c for x, _ in self.main)
                pair = role and self.chars[c] % 3 in (1, 2) and (on or star >= fielded[-1])
                coin = role and c in world.coin and calm and sum(self.chars[x] for x in world.coin) < 2
                # 没站满、或者输得分不出好坏时：按星级
                crude = role and (len(self.main) < self.slots() or (self.base < 0.2 and star > low))
                want = gain > EPS or pair or coin or crude
            if not want or not (self.gold >= star or (role and self.fund(star, below=star))):
                continue
            self.gold -= star
            if role:
                self.chars[c] += 1
                self.since.setdefault(c, self.round)
            else:
                self.equips[c] += 1
            self.settle()

    def enrich(self, rival: np.ndarray | None) -> None:
        """战力富余时带财富牌：把手里的财富牌换上去，换完对这一回合的对手得分还够（知道对手是谁时：还打得赢）才换，最多带两张。"""
        world, cards = self.world, self.world.cards
        for _ in range(2):
            units = list(self.main)
            held = [c for c in self.chars if c in world.coin]
            if not held or sum(cards.base[c] in world.coin for c, _ in units) >= 2:
                return
            around = [(*units[:i], (c, units[i][1]), *units[i + 1 :]) for c in held for i in range(len(units))]
            around = [x for x in around if x != self.main and self.owns(x)]
            if not around:
                return
            values = self.score(around)
            k = int(values.argmax())
            if rival is None:  # 只看这一回合的对手（前一半）
                now = self.rivals[: len(self.rivals) // 2]
                fine = float(np.asarray(cards.engine.cross(to_array([around[k]]), now)).mean()) >= RICH
            else:
                fine = self.beats(around[k], rival)
            if not fine:
                return
            self.main, self.base = around[k], float(values[k])

    def beats(self, lineup: Lineup, rival: np.ndarray) -> bool:
        return bool(lineup) and float(self.world.cards.engine.cross(to_array([lineup]), rival)[0, 0]) == 1

    # —— 备战 ——
    def prepare(self, meta: list[Lineup], rival: Lineup | None) -> Lineup:
        """选定对手之后的备战：升级、看商店、刷新，返回上场的阵容。rival 给了就是针对着它准备，没给就按这一回合
        一般的对手准备。平时攒钱，攒够了一次升级、刷一波；估计打不过时也升级、刷新，刷到估计打得过或者没钱。"""
        route, need = self.route, self.world.params.xp
        target = to_array([rival]) if rival is not None else None
        if rival is None:
            self.rivals, self.weights = to_array(meta), np.full(len(meta), 1 / len(meta))
        else:
            self.rivals = to_array([rival, *meta])
            self.weights = np.array([0.6] + [0.4 / len(meta)] * len(meta))

        def pressed() -> bool:
            return not self.beats(self.main, target) if target is not None else self.base < NEED

        def level_up() -> None:
            self.gold -= need[self.level - 1] - self.xp
            self.level, self.xp = self.level + 1, 0
            self.settle(12)

        self.main = ()
        self.settle(12)
        fee = need[self.level - 1] - self.xp if self.level < 7 else 10**6
        burst = self.fund(fee + KEEP[route])
        if burst:
            level_up()
        self.shop(not pressed())
        if route == "plain":
            while self.gold > (30 if self.level < 7 else 10):
                self.gold -= 1
                self.rolls += 1
                self.shop(False)
            self.settle(12)
            self.tidy()
            return self.main
        tight = pressed()
        if tight and self.level < 7 and not burst and self.fund(need[self.level - 1] - self.xp):
            level_up()
            burst = True
        if self.level == 7 and self.gold >= FLOOR[route] + (30 if route == "saver" else 10):
            burst = True
        floor = (0 if self.life <= 2 else 10) if tight else FLOOR[route] if burst else 10**6
        if not tight and self.level < 5:  # 等级低时不值得多刷
            floor = max(floor, self.gold - 10)
        if tight:  # 有压力时一回合最多花掉一半；再攒一两回合就升得起级的先不刷，留着升级
            wait = self.world.params.income + 1
            soon = (
                self.level < 7 and self.gold + wait * (2 if route == "power" else 1) >= need[self.level - 1] - self.xp
            )
            floor = 10**6 if soon and self.life > 1 else max(floor, self.gold // 2)
        # 刷几次按进来时的钱算；买牌的钱不够时卖手里用不上的（原价），所以买牌不占刷新的钱
        for _ in range(max(0, min(60, self.gold - floor))):
            if (tight and not pressed()) or not self.fund(1):
                break
            self.gold -= 1
            self.rolls += 1
            self.shop(not tight)
        self.settle(12)
        if target is not None and not self.beats(self.main, target):
            self.rivals, self.weights = target, np.ones(1)
            self.settle(2 * CHANGES)
        if target is None or self.beats(self.main, target):
            self.enrich(target)
        self.tidy()
        return self.main

    def keep(self) -> tuple:
        return (self.gold, self.level, self.xp, Counter(self.chars), Counter(self.equips), dict(self.since), self.main,
                self.deck.getstate(), self.rolls)  # fmt: skip

    def back(self, kept: tuple) -> None:
        self.gold, self.level, self.xp, chars, equips, since, self.main, deck, self.rolls = kept
        self.chars, self.equips, self.since = Counter(chars), Counter(equips), dict(since)
        self.deck.setstate(deck)

    def attempt(self, meta: list[Lineup], rival: Lineup, aimed: bool) -> tuple[Lineup, float]:
        lineup = self.prepare(meta, rival if aimed else None)
        cards = self.world.cards
        return lineup, float(cards.engine.cross(to_array([lineup]), to_array([rival]))[0, 0]) if lineup else 0.0

    def taste(self, meta: list[Lineup], foe: Lineup, kept: tuple) -> dict:
        """试打一遍精英（不算进这一局）：按一般的对手准备打一次；输了只调阵容（不花钱）再打；再输就针对着它重做备战。
        记下各一步的结果，和两种备战各刷了几次、剩多少钱。"""
        target = to_array([foe])
        before = self.rolls
        _, first = self.attempt(meta, foe, False)
        blind = (self.rolls - before, self.gold)
        self.rivals, self.weights = target, np.ones(1)
        self.settle(2 * CHANGES)
        free = self.beats(self.main, target)
        self.back(kept)
        _, paid = self.attempt(meta, foe, True)
        aimed = (self.rolls - before, self.gold)
        self.back(kept)
        return {"first": first, "free": free, "paid": paid, "blind": blind, "aimed": aimed, "foe": self.value(foe)}

    # —— 一回合 ——
    def play(self, shadow: bool) -> bool:
        """打一回合，返回还活着没有。shadow：没选的那个对手也照第一次打的样子试一遍（只记结果，定曲线用）。"""
        world, cards, rng, params, r = self.world, self.world.cards, self.rng, self.world.params, self.round
        # 一般的对手：这一回合的和往后两回合的各一半（备战时往前看一点）
        ahead = min(r + 2, ROUNDS)
        metas = [[world.foe(rng, at, pick) for at in (r, ahead) for _ in range(8)] for pick in (0, 1)]
        self.rivals, self.weights = to_array(metas[1][:8]), np.full(8, 1 / 8)
        self.main = ()
        self.settle(12)
        pick = int(self.base >= DARE[self.route])
        drawn = [world.draw(rng, r, 0), world.draw(rng, r, 1)]
        rivals = [x[0] for x in drawn]
        kept = self.keep()
        before = self.rolls
        aimed = rng.random() < params.skill * (1 - params.mask)  # 对手的信息遮住了：第一次更难针对着准备
        elite = None
        if (world.elite or world.elite_plus) and r in ELITE:
            if world.elite_plus:
                foe = world.draw(rng, r, 1, world.elite_plus)[0]
            else:
                foe = world.foe(rng, min(r + world.elite, ROUNDS), 1)
            if world.elite_take:
                pick, rivals[1] = 1, foe
            else:
                elite = self.taste(metas[1], foe, kept)
        first = [None, None]
        if shadow:
            _, first[1 - pick] = self.attempt(metas[1 - pick], rivals[1 - pick], aimed)
            self.back(kept)
        used, result, lineup = 0, 0.0, ()
        for attempt in range(self.tries):
            self.back(kept)
            lineup, result = self.attempt(
                metas[pick], rivals[pick], aimed if attempt == 0 else rng.random() < params.again
            )
            used = attempt
            if attempt == 0:
                first[pick] = result
            if result > 0:
                break
        rival = to_array([rivals[pick]])
        earned = float(cards.engine.wealth(to_array([lineup]), rival)[0, 0]) if lineup else 0.0
        stars = Counter((cards.star[c], cards.awake(c)) for c, _ in lineup)
        age = [r - self.since.get(cards.base[c], r) for c, _ in lineup]
        self.log.append({
            "round": r, "level": self.level, "value": self.value(lineup), "units": len(lineup), "pick": pick,
            "result": result, "first": first, "retries": used, "life": self.life, "gold": self.gold,
            "refresh": self.rolls - before, "wealth": earned, "plain": [stars[(k, False)] for k in range(1, 6)],
            "awake": [stars[(k, True)] for k in range(1, 6)], "age": age, "lineup": [list(u) for u in lineup],
            "foe": self.value(rivals[pick]), "kind": [x[1] for x in drawn], "elite": elite,
            "source": [world.source[x[0]] for x in drawn],
        })  # fmt: skip
        gain = earned
        if result == 1 and world.elite_take and r in ELITE:  # 精英：两个高级种族包和 10 金币
            for _ in range(2):
                self.gift("c", max(3, upto(PACKS["strong"], r)[1]))
            gain += upto(STRONG_GOLD, r) * world.bonus + world.prize if world.prize else 10
        elif result == 1:
            self.gift(*upto(PACKS["strong" if pick else "weak"], r))
            gain += upto(STRONG_GOLD, r) * world.bonus if pick else 0
        elif result == 0:
            self.life -= 1
            gain += params.comp
        if self.life == 0 or r == ROUNDS:
            return False
        if r in TALENT_ROUNDS:
            gain += params.talent_gold[params.order[TALENT_ROUNDS.index(r)] - 1]
        kept_gold = self.gold + gain
        self.gold = int(kept_gold + params.income + min(params.interest, kept_gold // 10))
        self.xp += params.free
        while self.level < 7 and self.xp >= params.xp[self.level - 1]:
            self.xp -= params.xp[self.level - 1]
            self.level += 1
        self.round += 1
        return True


_world: World | None = None


def _start(
    tiers: Path,
    changes: dict,
    pool: Path,
    curve: Path,
    share: tuple[float, float],
    bonus: float,
    harder: float,
    elite: float,
    choose: int,
    prize: float,
    gear: bool,
    mix: float,
) -> None:
    global _world
    _world = World(tiers, build(changes), pool, curve, share, bonus)
    _world.harder, _world.elite_take, _world.choose, _world.prize = harder, elite < 0, choose, prize
    _world.gear, _world.mix = gear, mix
    if abs(elite) >= 1:
        _world.elite = int(abs(elite))
    else:
        _world.elite_plus = abs(elite)


def _one(job: tuple[str, int, int, bool]) -> dict:
    route, tries, seed, shadow = job
    assert _world is not None
    player = Player(_world, route, tries, seed)
    while player.play(shadow):
        pass
    last = player.log[-1]
    return {"route": route, "tries": tries, "clear": last["round"] == ROUNDS and last["result"] == 1, "log": player.log}


def run(args: argparse.Namespace) -> None:
    changes = {key: json.loads(text) for key, text in (item.split("=") for item in args.set)}
    jobs = [
        (route, int(t), args.seed + seed, args.shadow)
        for route in args.routes.split(",")
        for t in args.tries.split(",")
        for seed in range(args.runs)
    ]
    weak, strong = (float(x) for x in args.share.split(","))
    share = (weak, strong)
    start = (
        args.tiers,
        changes,
        args.pool,
        args.curve,
        share,
        args.bonus,
        args.harder,
        args.elite,
        args.choose,
        args.prize,
        args.gear,
        args.mix,
    )
    with ProcessPoolExecutor(args.workers, initializer=_start, initargs=start) as pool, args.out.open("w") as file:
        for i, row in enumerate(pool.map(_one, jobs, chunksize=2)):
            file.write(json.dumps(row, ensure_ascii=False) + "\n")
            if i % 100 == 0:
                print(f"{i + 1}/{len(jobs)}", file=sys.stderr, flush=True)


def pool(args: argparse.Namespace) -> None:
    """对手池：第一层各档的均衡阵容，加上对局里机器人上场的阵容（每个回合最多 cap 套），都量一个强度分。"""
    ruler = Ruler(args.tiers)
    lineups: dict[Lineup, tuple[int, int]] = {}
    for tier in ruler.tiers:
        for i in np.argsort(-np.asarray(tier["weights"], dtype=float))[:PANEL]:
            lineups.setdefault(tuple(tier["lineups"][i]), (0, -1))
    rng = random.Random(0)
    rounds: dict[int, list[Lineup]] = {}
    for path in args.runs:
        with path.open() as file:
            for line in file:
                for x in json.loads(line)["log"]:
                    if x["lineup"]:
                        rounds.setdefault(x["round"], []).append(tuple(tuple(u) for u in x["lineup"]))
    for r, found in rounds.items():
        for lineup in rng.sample(found, min(len(found), args.cap)):
            lineups.setdefault(lineup, (1, r))
    keys = list(lineups)
    rating = ruler.rate(keys)
    args.out.write_text(json.dumps({
        "lineups": keys, "rating": [round(float(x), 3) for x in rating], "kind": [lineups[k][0] for k in keys],
        "round": [lineups[k][1] for k in keys], "value": [round(ruler.value(k), 1) for k in keys],
    }))  # fmt: skip
    print(
        f"对手池 {len(keys)} 套：均衡 {sum(1 for k in keys if lineups[k][0] == 0)}，"
        f"凑出来的 {sum(1 for k in keys if lineups[k][0])}"
    )


def fit(args: argparse.Namespace) -> None:
    """定曲线。没给对局：按第二层候选参数的曲线起步。给了：攒钱型第一次打弱对手、战力型第一次打强对手的胜率
    离目标差多少，对手的强度分就挪多少（乘 rate），再抹平、保证不往下掉、强的不比弱的弱。"""
    if not args.runs:
        battle = Battle(args.tiers)
        params = build({"mid": 8, "width": 2.5, "scale_s": 1.6})
        foes = params.opponents(battle)
        curve = {
            name: [battle.rating(*foes[r][k][0]) for r in range(ROUNDS)] for k, name in enumerate(("weak", "strong"))
        }
        args.out.write_text(json.dumps(curve))
        return
    curve = json.loads(args.curve.read_text())
    seen = {0: np.zeros((ROUNDS, 2)), 1: np.zeros((ROUNDS, 2))}
    for path in args.runs:
        with path.open() as file:
            for line in file:
                row = json.loads(line)
                for pick in (0, 1):
                    if row["route"] == "power" or (row["route"] == "saver" and pick == 0):
                        for x in row["log"]:
                            if x["first"][pick] is not None:
                                seen[pick][x["round"] - 1] += (x["first"][pick] == 1, 1)
    out = {}
    for pick, table in seen.items():
        name = "strong" if pick else "weak"
        got = (table[:, 0] + 1) / (table[:, 1] + 2)
        want = np.array([lerp(TARGET[name], r) for r in range(1, ROUNDS + 1)])
        move = args.rate * (np.log(got / (1 - got)) - np.log(want / (1 - want)))
        new = np.array(curve[name]) + np.clip(move, -args.step, args.step)
        smooth = np.convolve(np.pad(new, 1, mode="edge"), [0.2, 0.6, 0.2], mode="valid")
        smooth[-1] = new[-1]  # 最后一关单独定
        out[name] = smooth
        print(name, "胜率", " ".join(f"{x:.2f}" for x in got), file=sys.stderr)
        print(name, "目标", " ".join(f"{x:.2f}" for x in want), file=sys.stderr)
    out["weak"] = np.maximum.accumulate(out["weak"])
    out["strong"] = np.maximum.accumulate(np.maximum(out["strong"], out["weak"] + 0.1))
    args.out.write_text(json.dumps({k: [round(float(x), 3) for x in v] for k, v in out.items()}))
    for name in ("weak", "strong"):
        print(name, "强度", " ".join(f"{x:.1f}" for x in out[name]), file=sys.stderr)


GAME = DATA.parents[1] / "data"
"""游戏的数据目录：回合表 adventure.json、对手库 opponents.json"""
KINDS = ("meta", "built")
"""对手池里的 kind 0、1 在游戏里的名字：均衡的、凑出来的"""
STRONG_BONUS = 2
"""游戏里强对手的金币是 STRONG_GOLD 的几倍（定曲线时的 --bonus）"""
KEEP_EACH = 150
"""导出：每个目标分、每一类最多留几套"""
SAME = 2
"""导出：角色完全一样（只是顺序、装备不同）的阵容，每个目标分、每一类最多留几套"""
WIDTH = 0.15
"""抽对手时先取目标分上下这么多以内的，不到 FEW 套就把范围翻倍（游戏里同样：AdventureRun._draw_foe）"""
FEW = 6


def code(ids: list[str], lineup: Lineup) -> str:
    """阵容码，用英文 id 写（觉醒牌是原卡的 id 加 *）。"""

    def one(k: int) -> str:
        return ids[k].removesuffix("_awakened") + "*" if ids[k].endswith("_awakened") else ids[k]

    return " / ".join(one(c) + (f"+{one(e)}" if e >= 0 else "") for c, e in lineup)


def targets(rules: dict) -> set[tuple[float, int]]:
    """回合表里各难度、各回合用得到的（目标强度分, 哪一类）：弱、强对手各一个分（第 4 回合起加上难度的 harder），
    两类里按 share 抽得到的都要；精英是事件下一回合强对手的分加 elite_plus，只从均衡的里抽。"""
    found = set()
    rounds = rules["rounds"]
    for level in rules["difficulties"].values():
        for r, info in enumerate(rounds, 1):
            plus = level["harder"] if r >= 4 else 0.0
            for pick in ("weak", "strong"):
                share = level["share"][pick]
                found.update((info[pick] + plus, kind) for kind in (0, 1) if (share if kind else 1 - share) > 0)
            elite = info["event"].get("elite_plus")
            if elite is not None and r < len(rounds):
                later = rounds[r]["strong"] + (level["harder"] if r + 1 >= 4 else 0.0)
                found.add((later + elite, 0))
    return found


def write_rules(path: Path, rules: dict) -> None:
    """回合表写回去：第二层的每一项一行（每个回合、每个难度、每个分组）。"""

    def one(value: object) -> str:
        return json.dumps(value, ensure_ascii=False)

    blocks = []
    for key, value in rules.items():
        if isinstance(value, dict):
            inner = ",\n".join(f"    {one(k)}: {one(v)}" for k, v in value.items())
            blocks.append(f"  {one(key)}: {{\n{inner}\n  }}")
        elif key == "rounds":
            inner = ",\n".join(f"    {one(v)}" for v in value)
            blocks.append(f"  {one(key)}: [\n{inner}\n  ]")
        else:
            blocks.append(f"  {one(key)}: {one(value)}")
    path.write_text("{\n" + ",\n".join(blocks) + "\n}\n", encoding="utf-8")


def spread(near: list[int], source: list[str], lineups: list, rng: random.Random) -> list[int]:
    """从一批阵容（池里的下标）里留 KEEP_EACH 套：各个来源轮着取一套，角色完全一样的最多留 SAME 套。"""
    groups: dict[str, list[int]] = {}
    for i in near:
        groups.setdefault(source[i], []).append(i)
    for rows in groups.values():
        rng.shuffle(rows)
    same: Counter[tuple] = Counter()
    kept: list[int] = []
    while groups and len(kept) < KEEP_EACH:
        for name in sorted(groups):
            rows = groups[name]
            while rows:
                i = rows.pop()
                key = tuple(sorted(c for c, _ in lineups[i]))
                if same[key] < SAME:
                    same[key] += 1
                    kept.append(i)
                    break
            if not rows:
                del groups[name]
            if len(kept) == KEEP_EACH:
                break
    return kept


def export(args: argparse.Namespace) -> None:
    """导出游戏的对手库 data/opponents.json：对手池里只留回合表用得到的强度分附近的。
    每个目标分、每一类：先取上下 WIDTH 以内的（不到 FEW 套就翻倍），再留 KEEP_EACH 套：各个来源（池的 source：
    原有的均衡阵容、对局里的、变异的、各个主题）轮着取，角色完全一样的最多留 SAME 套；去掉重复，按强度分排。
    --rounds：先把曲线（--curve）的强度分和强对手的金币写进回合表 data/adventure.json。"""
    rules_path = GAME / "adventure.json"
    rules = json.loads(rules_path.read_text())
    if args.rounds:
        curve = json.loads(args.curve.read_text())
        for r, info in enumerate(rules["rounds"], 1):
            info["weak"], info["strong"] = curve["weak"][r - 1], curve["strong"][r - 1]
            info["gold"] = upto(STRONG_GOLD, r) * STRONG_BONUS
        write_rules(rules_path, rules)
    found = json.loads(args.pool.read_text())
    source = found.get("source") or [KINDS[k] for k in found["kind"]]
    cards = GoldCards(TEMPLATES, economy=True)
    kinds: list[tuple[np.ndarray, list[int]]] = []
    for kind in (0, 1):
        rows = sorted((s, i) for i, (s, k) in enumerate(zip(found["rating"], found["kind"], strict=True)) if k == kind)
        kinds.append((np.array([s for s, _ in rows]), [i for _, i in rows]))
    rng = random.Random(0)
    keep: set[int] = set()
    for want, kind in sorted(targets(rules)):
        scores, index = kinds[kind]
        width = WIDTH
        while True:
            lo, hi = (int(x) for x in np.searchsorted(scores, [want - width, want + width]))
            if hi - lo >= FEW or (lo == 0 and hi == len(scores)):
                break
            width *= 2
        keep.update(spread(index[lo:hi], source, found["lineups"], rng))
    rows = []
    for i in sorted(keep, key=lambda i: (found["rating"][i], i)):
        lineup = tuple((int(c), int(e)) for c, e in found["lineups"][i])
        if abs(worth(cards, lineup) - found["value"][i]) > 0.06:
            sys.exit(f"对手池和现在的卡牌对不上（{code(cards.ids, lineup)}），先重新量强度分（trial pool）")
        rating, kind = round(found["rating"][i], 2), KINDS[found["kind"][i]]
        rows.append({"code": code(cards.ids, lineup), "rating": rating, "kind": kind})
    out = GAME / "opponents.json"
    out.write_text("[\n" + ",\n".join(json.dumps(x, ensure_ascii=False) for x in rows) + "\n]\n", encoding="utf-8")
    counts = Counter(x["kind"] for x in rows)
    print(f"对手库 {len(rows)} 套（{'、'.join(f'{k} {counts[k]}' for k in KINDS)}），{len(targets(rules))} 个目标分")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["run", "pool", "fit", "export"])
    parser.add_argument("runs_in", nargs="*", type=Path, help="pool、fit：对局的文件")
    parser.add_argument("--tiers", type=Path, default=OUT)
    parser.add_argument("--runs", type=int, default=20)
    parser.add_argument("--seed", type=int, default=0)
    parser.add_argument("--routes", default=",".join(ROUTES))
    parser.add_argument("--tries", default="2")
    parser.add_argument("--workers", type=int, default=2)
    parser.add_argument("--pool", type=Path, default=ADVENTURE / "pool.json")
    parser.add_argument("--curve", type=Path, default=ADVENTURE / "curve.json")
    parser.add_argument("--share", default=",".join(str(x) for x in SHARE), help="弱、强对手里凑出来的阵容占多少")
    parser.add_argument("--bonus", type=float, default=1.0, help="强对手给的金币乘多少")
    parser.add_argument("--harder", type=float, default=0.0, help="第 4 回合起对手的强度分整体加多少")
    parser.add_argument(
        "--elite",
        type=float,
        default=0,
        help="精英：1 以上是往后几回合的强对手，不到 1 是这一回合强对手的强度分加多少；负数是真的打（每次都接）",
    )
    parser.add_argument("--choose", type=int, default=1, help="卡包是几张里选一张（1 是随机给一张）")
    parser.add_argument("--prize", type=float, default=0, help="精英的金币：0 是固定 10 个，不然是强对手的金币加多少")
    parser.add_argument("--mix", type=float, default=0, help="2★、4★ 的卡包有多少换成种族包、装备包")
    parser.add_argument("--gear", action="store_true", help="装备也按原价卖")
    parser.add_argument("--shadow", action="store_true", help="没选的那个对手也试一遍")
    parser.add_argument("--cap", type=int, default=600, help="pool：每个回合最多收多少套凑出来的阵容")
    parser.add_argument("--rate", type=float, default=0.8, help="fit：胜率差多少挪多少")
    parser.add_argument("--step", type=float, default=2.0, help="fit：一次最多挪多少")
    parser.add_argument("--out", type=Path, default=OUT / "trial.jsonl")
    parser.add_argument("--set", nargs="*", default=[])
    parser.add_argument("--rounds", action="store_true", help="export：先把曲线的强度分和强对手的金币写进回合表")
    args = parser.parse_args()
    if args.command == "run":
        run(args)
    elif args.command == "export":
        export(args)
    else:
        args.runs = args.runs_in
        (pool if args.command == "pool" else fit)(args)


if __name__ == "__main__":
    main()
