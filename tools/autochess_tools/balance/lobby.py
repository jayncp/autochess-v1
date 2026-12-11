"""整局模拟：几个玩家各按一种打法，照经济系统的规则逐回合刷商店、买牌、升级、对战，按名次演化出环境，
并且每一类玩法（体系 × 星级 × 经济）、每一种核心牌各留一种最好的打法，让搜索多试几种路线。
做法、结果和读数时的注意事项见 docs/plans/archive/route-sim.md，用法见 tools/README.md。
一种打法算哪一类看它的目标阵容，所以只有主目标和备选同属一类的打法才能当某一类的代表；
报告里另外按实际上场的阵容统计（计划和实际上场的可以差很远）。

用法（在 tools/ 下）：
  uv run --group balance python -m autochess_tools.balance.lobby run [--minutes N] [--seed N] [--threads N] [--fresh]
      [--out 目录] [--players 8] [--start 目录或 best 文件 ...]
  uv run --group balance python -m autochess_tools.balance.lobby report [--seed N ...] [--out 目录] [--games N]
  uv run --group balance python -m autochess_tools.balance.lobby check --change 改过的卡.json [--cards id,id]
      [--seed N ...] [--out 目录]

几个种子各跑各的（互相不交换打法：交换会让几个环境收拢成同一套阵容），存在同一个目录；
report 给几个种子就把它们的环境合在一起统计，check 在合起来的环境里量一处数据改动。

一局怎么打在 Rust 里（engine/py/src/lobby.rs）：牌库几个人共用，三张同名角色合成觉醒版，备战席 8 格。
打法是一组参数（`Policy`）：过渡阵容、目标阵容（主目标和备选）、第几回合转向、留多少金币、第几回合起不留、
各等级在第几回合买到、凑不齐时多久换备选。
财富牌也在牌库里，每场打完按双方各自触发的财富加金币。经济这一项除了速升、正常、存钱还有"打钱"：
过渡阵容里带两张以上财富牌的打法，单独算一类，开局就放进几种起点（见 `World.greedy_policy`）。

一轮：环境演化几步（名次好于平均的打法占比上升）→ 造新打法（改环境里的、改各类玩法里最好的、凭空造一些）
→ 放进环境里打整局，名次好于平均的加进环境；每一类玩法里比现有那种更好的，换上去。
"""

import argparse
import json
import os
import random
import signal
import sys
import time
from collections import Counter, defaultdict
from collections.abc import Sequence
from dataclasses import dataclass, field, replace
from functools import cached_property
from pathlib import Path

import numpy as np
from autochess_engine import Rules

from autochess_tools import data
from autochess_tools.awaken import TEMPLATES
from autochess_tools.balance import DATA
from autochess_tools.balance.gold import GoldCards
from autochess_tools.balance.meta import MAX_UNITS, Lineup
from autochess_tools.economy.model import KINDS, load

BENCH = 8
"""备战席的格数"""
MAX_ROUND = 40
"""到这个回合还没打完就按生命值排名次（正常不会到）"""
MARKS = (3, 5, 8, 11, 14, 17, 20)
"""报告里看这几个回合各人实际上场的阵容"""
EVOLVE_STEPS = 1
"""每一轮造新打法之前，环境先演化几步"""
RATE = 1.0
"""演化的快慢：占比乘上 exp(RATE × 和平均的差距)。太快环境会来回摆"""
ACTIVE = 2e-4
"""占比到这个数的打法算"在用"（只用来在日志里数个数）"""
FLOOR = 1e-6
"""进过环境的打法占比的下限：留一点，环境变了能涨回来"""
FADE = 0.88
"""报告用的平均环境里，每演化一步（现在一轮一步）以前的环境打几折：大约只看最近七八轮。
环境一轮和一轮之间会摆，所以不直接用最新的一轮；看得太长又会压着过时的打法（0.995 时集结、狂暴多算了近两成）"""
LEADING = 30
"""每个种子把占比最大的这么多种打法（加上各类玩法的代表）另存一份（best 文件），下一次可以用 --start 放进开局"""
NEW_SHARE = 0.02
"""一轮新加的打法合起来先占这么多"""
MARGIN = 0.01
"""新打法的名次得分要比平均高出这么多才加进环境"""
CORE_TESTS = 120
"""每一轮最多细量这么多种"核心牌没见过或者想换上去"的新打法（见 World.core）"""
CORE_FLOOR = 0.4
"""按核心牌留的代表，名次得分到这个数才拿来改出新打法、粗量到这个数才细量"""
PLAYABLE, UNPLAYABLE = 0.45, 0.30
"""一类玩法里最好的打法进前一半的比例：到 PLAYABLE 算可玩，不到 UNPLAYABLE 算玩不了"""
OUT = DATA / "runs" / "lobby"
SEEDS = DATA / "runs" / "gold"

SYSTEMS = {
    "腐蚀": ("corrode",),
    "盾": ("shelter", "sturdy", "halve_pre_battle_damage", "halve_noncombat_damage"),
    "狂暴": ("rage",),
    "集结": ("rally",),
    "振奋支援": ("inspire", "support"),
    "协战": ("assist",),
    "致命": ("lethal",),
}
"""体系：阵容里带这些词条的牌（角色和装备）最多的那一类；另有"大"（战斗力在同星级里靠前的角色）和"混搭" """
RARE = {"协战": 2, "致命": 2}
"""牌少的体系：有这么多张就算；别的体系要 3 张"""
BIG = {1: 8, 2: 10, 3: 15, 4: 17, 5: 16}
"""各星级里战斗力到多少算"大"（大约前两成）"""
TIERS = ("觉醒", "混合", "高星")
STYLES = ("速升", "正常", "存钱", "打钱")
GREEDY = ("全力打钱", "只带装备", "一直带着", "打钱升 7 级")
"""打钱的几种起点，见 World.greedy_policy"""
type Cell = tuple[str, str, str]


@dataclass(frozen=True)
class Policy:
    early: Lineup
    """前期的过渡阵容"""
    targets: tuple[Lineup, ...]
    """目标阵容：第一套是主目标，后面是备选"""
    switch: int
    """第几回合起转向目标阵容"""
    reserve: int
    """手里留多少金币不动"""
    allin: int
    """第几回合起一个都不留"""
    levels: tuple[int, ...]
    """第几回合起要升到 2…7 级（花金币买经验）"""
    patience: int
    """转向一套目标之后过这么多回合，凑到的还不到一半就换备选"""

    @cached_property
    def row(self) -> tuple:
        """传给 Rust 的格式。"""
        early = [list(unit) for unit in self.early]
        targets = [[list(unit) for unit in target] for target in self.targets]
        return (early, targets, self.switch, self.reserve, self.allin, list(self.levels), self.patience)


class World:
    """卡、规则和造打法的办法。"""

    def __init__(self, seed: int, changed: Sequence[data.Card] = ()) -> None:
        """changed：临时改过的卡（同 id 覆盖原卡），定点检查用。"""
        self.cards = cards = GoldCards(TEMPLATES, changed, economy=True)
        self.eco = eco = load()
        self.rng = random.Random(seed)
        origin = [cards.cards[cards.ids[b]] for b in cards.base]
        special = [bool(card.get("special_skills")) for card in origin]
        self.wealth = frozenset(k for k, b in enumerate(cards.base) if data.economy(cards.ids[b]))
        """财富牌（含觉醒版）"""
        self.rules = Rules(
            [list(odds) for odds in eco.odds],
            list(eco.slots),
            list(eco.xp),
            [list(stars) for stars in eco.copies],
            list(eco.shop),
            eco.round_xp,
            eco.round_gold,
            eco.start_gold,
            eco.refresh,
            eco.sell,
            list(eco.interest),
            list(eco.auctions),
            list(eco.talents),
            [(chance, list(gold)) for chance, gold in eco.talent_sets],
            float(eco.life),
            [float(x) for x in eco.damage],
            eco.win_gold,
            [list(table) for table in eco.streaks],
            BENCH,
            MAX_ROUND,
            [KINDS.index(kind) for kind in cards.kind],
            list(cards.star),
            list(cards.base),
            list(cards.twin),
            list(cards.usable),
            special,
            [k in self.wealth for k in range(len(cards.ids))],
        )
        normal = [k for k in range(len(cards.ids)) if cards.base[k] == k and cards.usable[k]]
        self.chars = {
            s: [k for k in normal if cards.kind[k] == "character" and cards.star[k] == s] for s in range(1, 6)
        }
        self.equips = {
            s: [k for k in normal if cards.kind[k] == "equipment" and cards.star[k] == s] for s in range(1, 6)
        }
        self.tags: list[frozenset[str]] = []
        """各卡属于哪些体系（觉醒版同原卡）"""
        for k in range(len(cards.ids)):
            card = cards.cards[cards.ids[cards.base[k]]]
            text = json.dumps(card)
            tags = {name for name, words in SYSTEMS.items() if any(f'"{word}"' in text for word in words)}
            if card["type"] == "character" and card["strength"] >= BIG[card["star"]]:
                tags.add("大")
            self.tags.append(frozenset(tags))
        self.plain = {s: [k for k in pool if not special[k] and k not in self.wealth] for s, pool in self.chars.items()}
        """没有特殊技能的角色：财富装备给它们带不亏"""
        self.systems = [*SYSTEMS, "大", "混搭"]
        self.index = {card: k for k, card in enumerate(cards.ids)}
        self.early_library, self.late_library = self.seeds((5, 8)), self.seeds((14, 17, 20))

    def seeds(self, turns: tuple[int, ...]) -> list[Lineup]:
        """按金币搜索存下的阵容（每个回合取最后加进去的那些，是对当时的环境最强的），当过渡阵容和目标阵容的来源。"""
        index = {card: k for k, card in enumerate(self.cards.ids)}
        found: list[Lineup] = []
        for turn in turns:
            path = SEEDS / f"{turn}.json"
            saved = json.loads(path.read_text())["pool"][-600:] if path.exists() else []
            lineups = (tuple((index[c], index[e] if e else -1) for c, e in x) for x in saved)
            found += [x for x in lineups if self.legal(x)]
        return found

    def legal(self, lineup: Lineup) -> bool:
        """1–7 个角色；同名的普通版最多两张（三张就合成了）；每种牌要的张数不超过牌库里的；都是商店里有的牌。"""
        cards = self.cards
        if not 0 < len(lineup) <= MAX_UNITS:
            return False
        need: Counter[int] = Counter()
        normal: Counter[int] = Counter()
        for c, e in lineup:
            base = cards.base[c]
            need[base] += 3 if cards.awake(c) else 1
            normal[base] += not cards.awake(c)
            if e >= 0:
                need[e] += 1
        return all(n <= 2 for n in normal.values()) and all(
            cards.usable[k] and n <= self.eco.copies[KINDS.index(cards.kind[k])][cards.star[k] - 1]
            for k, n in need.items()
        )

    def system(self, lineup: Lineup) -> str:
        count: Counter[str] = Counter(tag for unit in lineup for k in unit if k >= 0 for tag in self.tags[k])
        for name, least in RARE.items():
            if count[name] >= least:
                return name
        best = max((name for name in self.systems[:-1] if name not in RARE), key=lambda name: count[name])
        return best if count[best] >= 3 else "混搭"

    def tier(self, lineup: Lineup) -> str:
        cards = self.cards
        if sum(cards.star[c] >= 4 for c, _ in lineup) >= 2:
            return "高星"
        return "觉醒" if sum(cards.awake(c) for c, _ in lineup) >= 3 else "混合"

    def kind(self, lineup: Lineup) -> tuple[str, str]:
        return (self.system(lineup), self.tier(lineup))

    def pure(self, policy: Policy) -> bool:
        """备选和主目标是不是同一类（体系和星级都一样）：不是的话，主目标可能只是个名头。"""
        return all(self.kind(target) == self.kind(policy.targets[0]) for target in policy.targets[1:])

    def greedy(self, lineup: Lineup) -> bool:
        """带两张以上财富牌（角色、装备都算）。"""
        return sum(k in self.wealth for unit in lineup for k in unit) >= 2

    def cell(self, policy: Policy) -> Cell:
        """这种打法属于哪一类玩法：（体系, 星级, 经济），前两项看主目标；过渡阵容带两张以上财富牌的算打钱。"""
        style = "速升" if policy.levels[3] <= 8 else "存钱" if policy.reserve >= 20 and policy.allin >= 10 else "正常"
        style = "打钱" if self.greedy(policy.early) else style
        return (self.system(policy.targets[0]), self.tier(policy.targets[0]), style)

    def core(self, policy: Policy) -> str:
        """主目标里星级最高的两张角色（不分普通、觉醒）。体系 × 星级 × 经济分得粗，高星的终局阵容都挤在同一类里
        只留得下一种；按核心牌再留一份，不同的终局各自留得住。"""
        cards = self.cards
        bases = sorted({cards.base[c] for c, _ in policy.targets[0]}, key=lambda k: (-cards.star[k], k))
        return "+".join(cards.ids[k] for k in bases[:2])

    def show(self, lineup: Lineup) -> str:
        name = self.cards.name
        return " / ".join(name(c) + (f"+{name(e)}" if e >= 0 else "") for c, e in lineup)

    def describe(self, policy: Policy) -> str:
        levels = "、".join(str(at) if at < MAX_ROUND else "不买" for at in policy.levels)
        lines = [
            f"第 {policy.switch} 回合转向；留 {policy.reserve} 金币到第 {policy.allin} 回合；"
            f"升到 2–7 级的回合：{levels}；凑 {policy.patience} 回合不到一半换备选",
            f"过渡　{self.show(policy.early)}",
        ]
        lines += [f"{'目标' if k == 0 else '备选'}　{self.show(target)}" for k, target in enumerate(policy.targets)]
        return "\n".join(f"    {line}" for line in lines)

    # ---- 造打法 ----

    def pick_char(self, star: int, system: str | None) -> int:
        pool = self.chars[star]
        tagged = [k for k in pool if system in self.tags[k]]
        return self.rng.choice(tagged if tagged and self.rng.random() < 0.7 else pool)

    def pick_equip(self, top: int, system: str | None) -> int:
        pool = [k for s in range(1, top + 1) for k in self.equips[s]]
        tagged = [k for k in pool if system in self.tags[k]]
        return self.rng.choice(tagged if tagged and self.rng.random() < 0.5 else pool)

    def random_target(self, system: str | None = None, tier: str | None = None) -> Lineup | None:
        """凭空造一套目标阵容，尽量落在指定的体系和星级里。"""
        rng, cards = self.rng, self.cards
        system = system if system not in (None, "混搭") else None
        tier = tier or rng.choice(TIERS)
        size = 7 if tier == "高星" and rng.random() < 0.2 else 6
        tall = rng.randint(2, 4) if tier == "高星" else int(tier == "混合" and rng.random() < 0.3)
        stars = [rng.choice((4, 4, 5)) for _ in range(tall)] + [rng.choice((2, 3, 3, 3)) for _ in range(size - tall)]
        awake = rng.randint(3, 5) if tier == "觉醒" else rng.randint(0, 2)
        units = []
        for star in stars:
            c = self.pick_char(star, system)
            if star <= 3 and awake > 0 and cards.twin[c] >= 0:
                c, awake = cards.twin[c], awake - 1
            e = self.pick_equip(max(stars), system) if rng.random() < 0.85 else -1
            units.append((c, e))
        rng.shuffle(units)
        lineup = tuple(units)
        return lineup if self.legal(lineup) else None

    def random_early(self) -> Lineup:
        rng = self.rng
        if self.early_library and rng.random() < 0.7:
            return rng.choice(self.early_library)
        while True:
            units = tuple(
                (self.pick_char(rng.choice((1, 1, 2)), None), self.pick_equip(2, None) if rng.random() < 0.6 else -1)
                for _ in range(rng.randint(4, 5))
            )
            if self.legal(units):
                return units

    def wealth_gear(self, top: int) -> int:
        return self.rng.choice([k for s in range(1, top + 1) for k in self.equips[s] if k in self.wealth])

    def greedy_early(self, gear_only: bool = False) -> Lineup:
        """打钱的过渡阵容。全力：两张财富角色，加两三个没有特殊技能的便宜角色各带一件财富装备；
        gear_only：普通的过渡阵容，只给没有特殊技能的角色换上财富装备（不占角色位）。"""
        rng = self.rng
        for _ in range(50):
            if gear_only:
                units = list(self.random_early())
                hosts = [at for at, (c, _) in enumerate(units) if c in self.plain[self.cards.star[c]]]
                for at in rng.sample(hosts, min(len(hosts), rng.randint(2, 3))):
                    units[at] = (units[at][0], self.wealth_gear(3))
            else:
                earners = [k for s in (1, 2) for k in self.chars[s] if k in self.wealth]
                units = [(c, self.pick_equip(2, None) if rng.random() < 0.5 else -1) for c in rng.sample(earners, 2)]
                units += [
                    (rng.choice(self.plain[rng.choice((1, 2))]), self.wealth_gear(3)) for _ in range(rng.randint(2, 3))
                ]
                rng.shuffle(units)
            if self.greedy(tuple(units)) and self.legal(tuple(units)):
                return tuple(units)
        raise RuntimeError("造不出打钱的过渡阵容")

    def greedy_policy(self, start: str, system: str | None = None, tier: str | None = None) -> Policy | None:
        """打钱的一种起点（GREEDY）：
        全力打钱——财富角色加财富装备，第 7–10 回合转向；只带装备——财富装备挂在过渡角色上；
        一直带着——目标阵容里也留一两件财富装备（挂在没有特殊技能的角色上，没有就换进一个）；
        打钱升 7 级——攒着钱，第 13–16 回合升到 7 级。"""
        rng = self.rng
        target = self.random_target(system, tier)
        if target is None:
            return None
        levels = self.random_levels(None)
        reserve, allin = rng.choice((0, 0, 10)), rng.randint(10, 18)
        if start == "一直带着":
            units = list(target)
            hosts = [at for at, (c, _) in enumerate(units) if c in self.plain[self.cards.star[c]]]
            if not hosts:
                hosts = [rng.randrange(len(units))]
                units[hosts[0]] = (rng.choice(self.plain[rng.choice((2, 3))]), -1)
            for at in rng.sample(hosts, min(len(hosts), rng.randint(1, 2))):
                units[at] = (units[at][0], self.wealth_gear(3))
            target = tuple(units)
            if not self.legal(target):
                return None
        if start == "打钱升 7 级":
            early = (rng.randint(1, 3), rng.randint(2, 5), rng.randint(4, 8))
            levels = tuple(sorted((*early, *rng.sample(range(8, 17), 3))))
            reserve, allin = rng.choice((20, 30, 50)), rng.randint(12, 16)
        return Policy(
            early=self.greedy_early(gear_only=start == "只带装备"),
            targets=(target,),
            switch=rng.randint(7, 10) if start != "只带装备" else rng.randint(5, 14),
            reserve=reserve,
            allin=allin,
            levels=levels,
            patience=rng.randint(2, 6),
        )

    def random_levels(self, style: str | None) -> tuple[int, ...]:
        rng = self.rng
        spans = ((1, 3), (2, 6), (4, 10), (6, 8) if style == "速升" else (9, 16), (10, 22), (14, 26))
        levels = [rng.randint(low, high) for low, high in spans]
        for k in (4, 5):  # 后两级可以干脆不买
            if rng.random() < 0.4:
                levels[k] = MAX_ROUND
        return tuple(sorted(levels))

    def random_policy(self, cell: Cell | None = None) -> Policy | None:
        """凭空造一种打法；cell 给了就尽量落在这一类玩法里。"""
        rng = self.rng
        system, tier, style = cell or (None, None, None)
        if style == "打钱" or (style is None and rng.random() < 0.1):
            return self.greedy_policy(rng.choice(GREEDY), system, tier)
        target = None
        if cell is None and self.late_library and rng.random() < 0.6:
            target = rng.choice(self.late_library)
        target = target or self.random_target(system, tier)
        if target is None:
            return None
        saving = style == "存钱" or (style is None and rng.random() < 0.3)
        return Policy(
            early=self.random_early(),
            targets=(target,),
            switch=rng.randint(5, 14),
            reserve=rng.choice((20, 30, 50)) if saving else rng.choice((0, 0, 10)),
            allin=rng.randint(10, 18),
            levels=self.random_levels(style),
            patience=rng.randint(2, 6),
        )

    def edit(self, lineup: Lineup, top: int) -> Lineup | None:
        """改一套阵容：换一个角色、换或去掉装备、觉醒或取消觉醒、换位置、加人、减人。top 是角色最高几星。"""
        rng, cards = self.rng, self.cards
        units = list(lineup)
        system = self.system(lineup) if rng.random() < 0.6 else None
        at = rng.randrange(len(units))
        c, e = units[at]
        move = rng.random()
        if move < 0.3:
            star = min(top, max(1, cards.star[c] + rng.choice((-1, 0, 0, 0, 1))))
            new = self.pick_char(star, system)
            units[at] = (cards.twin[new] if cards.awake(c) and star <= 3 else new, e)
        elif move < 0.55:
            units[at] = (c, self.pick_equip(top, system) if rng.random() < 0.85 else -1)
        elif move < 0.7:
            units[at] = (cards.twin[c], e) if cards.twin[c] >= 0 else units[at]
        elif move < 0.85:
            other = rng.randrange(len(units))
            units[at], units[other] = units[other], units[at]
        elif move < 0.93 and len(units) < MAX_UNITS:
            units.insert(at, (self.pick_char(rng.randint(1, top), system), -1))
        elif len(units) > 3:
            units.pop(at)
        found = tuple(units)
        return found if found != lineup and self.legal(found) else None

    def mutate(self, policy: Policy, others: list[Policy]) -> Policy | None:
        """改一种打法：改一个参数、改主目标、改过渡阵容、加或换备选（取别的打法的主目标，模拟被抢牌时变阵；
        一半的时候只取和主目标同一类的，被抢牌时换成同一类的另一套）。"""
        rng = self.rng
        move = rng.random()
        if move < 0.35:
            which = rng.randrange(5)
            if which == 0:
                return replace(policy, switch=min(20, max(2, policy.switch + rng.choice((-3, -2, -1, 1, 2, 3)))))
            if which == 1:
                return replace(policy, reserve=rng.choice((0, 10, 20, 30, 50)))
            if which == 2:
                return replace(policy, allin=min(24, max(4, policy.allin + rng.choice((-3, -2, -1, 1, 2, 3)))))
            if which == 3:
                return replace(policy, patience=min(8, max(1, policy.patience + rng.choice((-1, 1)))))
            levels = list(policy.levels)
            k = rng.randrange(len(levels))
            moved = rng.randint(10, 24) if levels[k] >= MAX_ROUND else levels[k] + rng.choice((-3, -2, -1, 1, 2, 3))
            levels[k] = MAX_ROUND if k >= 4 and rng.random() < 0.15 else max(1, moved)
            return replace(policy, levels=tuple(sorted(levels)))
        if move < 0.75:
            target = self.edit(policy.targets[0], 5)
            return replace(policy, targets=(target, *policy.targets[1:])) if target else None
        if move < 0.87:
            if rng.random() >= 0.5:
                early = self.edit(policy.early, 3)
            elif self.greedy(policy.early):  # 打钱的打法换过渡阵容时还是打钱
                early = self.greedy_early(gear_only=rng.random() < 0.5)
            else:
                early = self.random_early()
            return replace(policy, early=early) if early else None
        if len(policy.targets) > 1 and rng.random() < 0.3:
            return replace(policy, targets=policy.targets[:1])
        spares = [other.targets[0] for other in others]
        if rng.random() < 0.5:
            spares = [x for x in spares if self.kind(x) == self.kind(policy.targets[0])]
        spare = rng.choice(spares) if spares else None
        if spare is None or spare in policy.targets:
            return None
        return replace(policy, targets=(policy.targets[0], spare, *policy.targets[1:2]))


@dataclass
class Meta:
    """打法库、环境（各打法的占比）和各类玩法里最好的打法。
    一种打法的得分是把它放进一局、其余玩家按环境抽，打完整局后的名次得分（第一名 1、最后一名 0，环境的平均是 0.5）。"""

    world: World
    players: int = 8
    pool: list[Policy] = field(default_factory=list)
    mix: np.ndarray = field(default_factory=lambda: np.zeros(0))
    """现在的环境：各打法的占比（只为了占一类玩法而留在库里的是 0）"""
    total: np.ndarray = field(default_factory=lambda: np.zeros(0))
    """历次环境的累加（以前的逐步打折，见 FADE）：报告用它归一后的长期平均"""
    elites: dict[Cell, int] = field(default_factory=dict)
    """各类玩法里现在最好的打法（库里的编号）"""
    cores: dict[str, tuple[int, float]] = field(default_factory=dict)
    """各种核心牌（World.core）现在最好的打法：（库里的编号, 上次量到的名次得分）"""
    steps: int = 0

    def __post_init__(self) -> None:
        self.index: dict[Policy, int] = {}
        self.points = [(self.players - place) / (self.players - 1) for place in range(1, self.players + 1)]

    def add(self, policies: list[Policy], share: float = 0.0) -> list[int]:
        """加进库，返回编号。share 是新打法合起来在环境里占多少（原有的按比例让出来）；库是空的时候平分。"""
        new = [p for p in dict.fromkeys(policies) if p not in self.index]
        if new:
            share = share if self.pool else 1.0
            self.mix = np.concatenate([self.mix * (1 - share), np.full(len(new), share / len(new))])
            self.total = np.concatenate([self.total, np.zeros(len(new))])
            for policy in new:
                self.index[policy] = len(self.pool)
                self.pool.append(policy)
        return [self.index[p] for p in policies]

    def average(self) -> np.ndarray:
        """长期平均的环境。"""
        return self.total / self.total.sum() if self.total.sum() > 0 else self.mix

    def rivals(self, mix: np.ndarray | None = None, cap: int = 2000) -> tuple[list[int], np.ndarray]:
        """环境里占比最大的那些打法和归一后的权重。"""
        mix = self.mix if mix is None else mix
        order = np.argsort(-mix)[:cap]
        chosen = order[mix[order] > 0]
        return [int(i) for i in chosen], mix[chosen] / mix[chosen].sum()

    def rank(self, targets: list[Policy], games: int, rivals: tuple[list[int], np.ndarray] | None = None) -> np.ndarray:
        """各 target 打法在环境里的成绩：（个数, 5）= 名次得分、平均名次、进前一半、拿第一、打到第几回合。"""
        if not targets:
            return np.zeros((0, 5))
        chosen, weights = rivals or self.rivals()
        rows = [self.pool[i].row for i in chosen] + [p.row for p in targets]
        return self.world.cards.engine.rank(
            self.world.rules,
            rows,
            [*map(float, weights), *([0.0] * len(targets))],
            list(range(len(chosen), len(rows))),
            games,
            self.players,
            self.points,
            self.world.rng.getrandbits(63),
        )

    def evolve(self, rounds: int, games: int) -> None:
        """环境演化几步：好于平均的占比上升。"""
        for _ in range(rounds):
            # 环境里的打法全部重新量：名次得分的平均按定义是 0.5，打不过平均的就让出占比。
            # （以前只量占比大的几种、在它们之间比，新进来的打法从不重量，打不过也不会被压下去）
            chosen, weights = self.rivals()
            got = self.rank([self.pool[i] for i in chosen], games, (chosen, weights))[:, 0]
            self.mix[chosen] *= np.exp(RATE * (got - 0.5))
            self.mix /= self.mix.sum()
            self.mix = np.where(self.mix > 0, np.maximum(self.mix, FLOOR), 0.0)
            self.mix /= self.mix.sum()
            self.steps += 1
            self.total = self.total * FADE + self.mix

    def grow(self, batch: int = 96, keep: int = 40, games: int = 200) -> tuple[float, int, int]:
        """一轮（见文件开头）。
        返回（新打法里最好的名次得分，越接近 0.5 越收敛；加进环境几种；有打法的玩法有几类）。"""
        world, rng = self.world, self.world.rng
        self.evolve(EVOLVE_STEPS, games // 2)
        chosen, weights = self.rivals()
        current = [self.pool[i] for i in chosen]
        best = [self.pool[i] for i in self.elites.values()]
        best += [self.pool[i] for i, score in self.cores.values() if score >= CORE_FLOOR]
        cells = [(s, t, y) for s in world.systems for t in TIERS for y in STYLES]
        made: list[Policy | None] = []
        for parent in rng.choices(current, weights=list(weights), k=batch) + rng.choices(best or current, k=batch):
            made.append(world.mutate(parent, best or current))
        made += [world.random_policy(rng.choice(cells) if rng.random() < 0.7 else None) for _ in range(batch)]
        fresh = [p for p in dict.fromkeys(made) if p is not None and p not in self.index]
        if not fresh:
            return 0.5, 0, len(self.elites)
        # 先粗量一遍，挑出好的再用四倍的局数细量（只量一遍的话，挑出来的最高分是运气）
        rough = self.rank(fresh, games)[:, 0]
        order = [int(i) for i in np.argsort(-rough)]
        # 每一类玩法里粗量最好的那种也细量：比这一类现有的好就换上去。备选不同类的不算（见 World.pure）
        champion: dict[Cell, int] = {}
        for i in order:
            if world.pure(fresh[i]):
                champion.setdefault(world.cell(fresh[i]), i)
        # 核心牌同理：粗量过得去的里面，每种核心牌最好的那种细量，和这种核心牌现有的代表一起重量
        challenger: dict[str, int] = {}
        for i in order:
            if rough[i] < CORE_FLOOR or len(challenger) >= CORE_TESTS:
                break
            challenger.setdefault(world.core(fresh[i]), i)
        tested = list(dict.fromkeys(order[: keep * 2] + list(champion.values()) + list(challenger.values())))
        fine = dict(zip(tested, self.rank([fresh[i] for i in tested], games * 4)[:, 0], strict=True))
        defended = [key for key in challenger if key in self.cores]
        again = self.rank([self.pool[self.cores[key][0]] for key in defended], games * 4)[:, 0]
        for key, score in zip(defended, again, strict=True):
            self.cores[key] = (self.cores[key][0], float(score))
        holders = list(self.elites.items())
        held = self.rank([self.pool[i] for _, i in holders], games * 4)[:, 0]
        standing = {cell: float(score) for (cell, _), score in zip(holders, held, strict=True)}
        winners = [i for i in order[: keep * 2] if fine[i] > 0.5 + MARGIN][:keep]
        self.add([fresh[i] for i in winners], share=NEW_SHARE)
        for cell, i in champion.items():
            if fine[i] > standing.get(cell, -1.0):
                self.elites[cell] = self.add([fresh[i]])[0]
        for key, i in challenger.items():
            if fine[i] > self.cores.get(key, (0, -1.0))[1]:
                self.cores[key] = (self.add([fresh[i]])[0], float(fine[i]))
        return max(fine.values()), len(winners), len(self.elites)


def first_pool(world: World, count: int = 300, greedy: int = 15, starts: Sequence[Policy] = ()) -> list[Policy]:
    """开局的打法：count 种随便造的，加上打钱的每种起点各 greedy 种，
    再加上 starts（以前几次留下的打法：演化不一定碰得到的路线直接放进来，用现在的数据重新量）。"""
    made = [world.random_policy() for _ in range(count * 3)]
    found = [p for p in dict.fromkeys(made) if p is not None][:count]
    for start in GREEDY:
        extra = (world.greedy_policy(start) for _ in range(greedy * 3))
        found += [p for p in dict.fromkeys(extra) if p is not None][:greedy]
    found += [p for p in starts if world.legal(p.early) and all(map(world.legal, p.targets))]
    return list(dict.fromkeys(found))


def starters(world: World, paths: Sequence[Path]) -> list[Policy]:
    """以前留下的打法：给的是存盘的目录（读里面各个种子的 best 文件）或者单个 best 文件。"""
    files = [file for path in paths for file in (sorted(path.glob("*.best.json")) if path.is_dir() else [path])]
    return [unpack(world, saved) for file in files for saved in json.loads(file.read_text())]


# ---- 存盘 ----


def state_path(out: Path, seed: int) -> Path:
    return out / f"{seed}.json"


def read(path: Path) -> dict:
    return json.loads(path.read_text()) if path.exists() else {"pool": [], "tops": [], "seconds": 0.0}


def pack(world: World, policy: Policy) -> dict:
    ids = world.cards.ids

    def lineup(units: Lineup) -> list:
        return [[ids[c], ids[e] if e >= 0 else ""] for c, e in units]

    return {
        "early": lineup(policy.early),
        "targets": [lineup(target) for target in policy.targets],
        "numbers": [policy.switch, policy.reserve, policy.allin, policy.patience],
        "levels": list(policy.levels),
    }


def unpack(world: World, saved: dict) -> Policy:
    index = world.index

    def lineup(units: list) -> Lineup:
        return tuple((index[c], index[e] if e else -1) for c, e in units)

    numbers = saved["numbers"]
    return Policy(
        lineup(saved["early"]), tuple(map(lineup, saved["targets"])), *numbers[:3], tuple(saved["levels"]), numbers[3]
    )


def restore(world: World, state: dict) -> Meta:
    meta = Meta(world, state.get("players", 8))
    meta.add([unpack(world, saved) for saved in state["pool"]])
    if "mix" in state:
        meta.mix, meta.total, meta.steps = np.array(state["mix"]), np.array(state["total"]), state["steps"]
        elites = {tuple(cell.split("|")): i for cell, i in state["elites"].items()}
        meta.elites = {cell: i for cell, i in elites.items() if world.pure(meta.pool[i])}
        meta.cores = {key: (i, score) for key, (i, score) in state.get("cores", {}).items()}
    return meta


def save(path: Path, content: dict | list) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(content, ensure_ascii=False))
    temporary.replace(path)


def write(path: Path, meta: Meta, state: dict) -> None:
    state["pool"] = [pack(meta.world, policy) for policy in meta.pool]
    state |= {"players": meta.players, "mix": meta.mix.tolist(), "total": meta.total.tolist(), "steps": meta.steps}
    state |= {"elites": {"|".join(cell): i for cell, i in meta.elites.items()}, "cores": meta.cores}
    save(path, state)


def best_path(out: Path, seed: int) -> Path:
    return out / f"{seed}.best.json"


def run(minutes: float, seed: int, fresh: bool, out: Path, batch: int, players: int, seeded: Sequence[Path]) -> None:
    path = state_path(out, seed)
    state = read(Path("/nonexistent") if fresh else path)
    world = World(seed * 1000 + len(state["tops"]))
    stop = False

    def halt(*_) -> None:
        nonlocal stop
        stop = True
        log("  收到中断，跑完这一轮就停")

    def log(text: str) -> None:
        print(text, file=sys.stderr, flush=True)

    signal.signal(signal.SIGINT, halt)
    signal.signal(signal.SIGTERM, halt)
    start = time.time()
    if state["pool"]:
        meta = restore(world, state)
        log(f"{meta.players} 人，种子 {seed}：接着上次的 {len(meta.pool)} 种打法、{len(state['tops'])} 轮")
    else:
        meta = Meta(world, players)
        meta.add(first_pool(world, starts=starters(world, seeded)))
        log(f"{players} 人，种子 {seed}：从 {len(meta.pool)} 种打法开始" + ("（含以前留下的）" if seeded else ""))
    while not stop and time.time() - start < minutes * 60:
        began = time.time()
        top, added, filled = meta.grow(batch=batch, keep=max(40, batch // 3))
        state["tops"].append(round(top, 4))
        state["seconds"] += time.time() - began
        write(path, meta, state)
        leading = [int(i) for i in np.argsort(-meta.mix)[:LEADING]] + list(meta.elites.values())
        save(best_path(out, seed), [pack(world, meta.pool[i]) for i in dict.fromkeys(leading)])
        log(
            f"  第 {len(state['tops'])} 轮：新打法最好的名次得分 {top:.3f}，加进环境 {added} 种，"
            f"库 {len(meta.pool)} 种（在用 {int((meta.mix > ACTIVE).sum())}），"
            f"有打法的玩法 {filled} 类、核心牌 {len(meta.cores)} 种，{time.time() - began:.0f} 秒"
        )
    log(f"停在第 {len(state['tops'])} 轮，再跑会接着来")


# ---- 报告 ----


def merged(world: World, metas: list[Meta]) -> Meta:
    """几个种子合成一个环境：各自长期平均的环境各占一份；每一类玩法的代表取放进合并的环境里最好的那个。"""
    if len(metas) == 1:
        return metas[0]
    meta = Meta(world, metas[0].players)
    for one in metas:
        chosen, weights = one.rivals(one.average())
        for i, weight in zip(meta.add([one.pool[i] for i in chosen]), weights, strict=True):
            meta.total[i] += weight
    meta.mix = meta.average()
    rivals = meta.rivals()
    holders = [(cell, one.pool[i]) for one in metas for cell, i in one.elites.items()]
    scores = meta.rank([policy for _, policy in holders], 800, rivals)[:, 0]
    best: dict[Cell, tuple[float, Policy]] = {}
    for (cell, policy), score in zip(holders, scores, strict=True):
        if score > best.get(cell, (-1.0, policy))[0]:
            best[cell] = (float(score), policy)
    meta.elites = {cell: meta.add([policy])[0] for cell, (_, policy) in best.items()}
    return meta


def settled(meta: Meta, chosen: list[int], weights: np.ndarray, steps: int) -> np.ndarray:
    """沉淀：几个种子合在一起之后互相没打过，平均的环境里也留着刚被压下去的打法；
    用之前让全部打法按名次再调几步（和演化同一个公式），占比才反映合起来之后谁打得过谁。"""
    for _ in range(steps):
        got = meta.rank([meta.pool[i] for i in chosen], 100, (chosen, weights))[:, 0]
        weights = weights * np.exp(RATE * (got - 0.5))
        weights /= weights.sum()
    return weights


def fielded(world: World, units: np.ndarray, alive: np.ndarray, place: np.ndarray) -> None:
    """每张牌：一局里任何一个回合档上场带过它的玩家占多少、这些玩家最后的名次。不挑活到后面的人，冷门牌也都列出来。"""
    cards = world.cards
    width, half = len(cards.ids), place.shape[1] // 2
    flat = place.reshape(-1)
    held = np.where(alive[..., None, None], units, -1)

    def ever(since: int) -> np.ndarray:
        cells = held[:, :, since:].reshape(len(flat), -1)
        hit = np.zeros((len(flat), width + 1), dtype=bool)  # -1（空位）落在最后一格
        hit[np.repeat(np.arange(len(flat)), cells.shape[1]), cells.ravel()] = True
        return hit[:, :width]

    whole, late = ever(0), ever(MARKS.index(11))

    def cell(mask: np.ndarray) -> str:
        if mask.sum() < 200:
            return f"{mask.mean():.1%} | –"
        return f"{mask.mean():.1%} | {flat[mask].mean():.2f}"

    print(
        f"\n**每张牌上过场的玩家**：一局里任何一个回合档上场带过它的玩家占比，和这些玩家最后的平均名次"
        f"（全体平均 {flat.mean():.2f}；不到 200 人的不列名次）。全部牌都列，看有没有没人用的。"
    )
    for kind, title in (("character", "角色"), ("equipment", "装备")):
        extra = " 普通版 | 名次 | 觉醒版 | 名次 |" if kind == "character" else ""
        print(f"\n{title}\n\n| 卡 | 星 | 上过场 | 名次 | 进前一半 |{extra} 第 11 回合以后 | 名次 |")
        print(f"|---|---|---|---|---|{'---|---|---|---|' if extra else ''}---|---|")
        rows = []
        for k in range(width):
            if cards.base[k] != k or cards.kind[k] != kind:
                continue
            twin = cards.twin[k]
            both = whole[:, k] | whole[:, twin] if twin >= 0 else whole[:, k]
            after = late[:, k] | late[:, twin] if twin >= 0 else late[:, k]
            top = f"{(flat[both] <= half).mean():.0%}" if both.sum() >= 200 else "–"
            line = f"| {cards.name(k)} | {cards.star[k]} | {cell(both)} | {top} |"
            if kind == "character":
                line += f" {cell(whole[:, k])} | {cell(whole[:, twin]) if twin >= 0 else '– | –'} |"
            rows.append((cards.star[k], -both.mean(), f"{line} {cell(after)} |"))
        for _, _, line in sorted(rows):
            print(line)
        used = sum(-share >= 0.01 for _, share, _ in rows)
        print(f"\n{len(rows)} 张里 {used} 张有 1% 以上的玩家上过场。")


def archetypes(
    world: World, policies: list[Policy], weights: np.ndarray, seats: np.ndarray, units: np.ndarray, alive: np.ndarray
) -> None:
    """按主目标的角色把打法归成几套（和已有的一套重合到六成就并进去），看每套多少人走、凑没凑成、名次。"""
    cards = world.cards
    base = np.array([*cards.base, -1])
    wanted = [frozenset(int(base[c]) for c, _ in policy.targets[0]) for policy in policies]
    groups: list[tuple[frozenset[int], int]] = []  # （这一套的角色, 代表打法）
    label = np.zeros(len(policies), dtype=int)
    for i in np.argsort(-weights):
        overlap = [len(wanted[i] & chars) / len(wanted[i] | chars) for chars, _ in groups]
        if overlap and max(overlap) >= 0.6:
            label[i] = int(np.argmax(overlap))
        else:
            label[i] = len(groups)
            groups.append((wanted[i], int(i)))
    place, policy = seats[:, :, 1].reshape(-1), seats[:, :, 0].reshape(-1)
    live = alive.reshape(len(place), -1)
    chars = base[units[..., 0]].reshape(len(place), len(MARKS), -1)
    need = np.zeros((len(policies), len(cards.ids) + 1), dtype=bool)
    for i, group in enumerate(wanted):
        need[i, list(group)] = True
    size = np.array([len(group) for group in wanted])
    done = np.zeros_like(live)
    for m in range(len(MARKS)):
        hit = np.zeros((len(place), len(cards.ids) + 1), dtype=bool)
        hit[np.repeat(np.arange(len(place)), chars.shape[2]), chars[:, m].ravel()] = True
        hit[:, -1] = False
        done[:, m] = ((hit & need[policy]).sum(axis=1) >= size[policy] - 1) & live[:, m]  # 差一张以内算凑成
    made = done.any(axis=1)
    when = np.where(made, np.array(MARKS)[done.argmax(axis=1)], 99)
    mine = label[policy]
    half = seats.shape[1] // 2
    print(
        f"\n**环境里的几套阵容**：{len(policies)} 种打法按主目标的角色归成 {len(groups)} 套"
        "（角色重合到六成的算一套），列有 1% 以上玩家走的。凑成是上场的角色和主目标差一张以内。\n"
    )
    print(
        "| 走的玩家 | 名次 | 进前一半 | 凑成 | 第 11 / 14 回合前凑成 | 凑成的名次 | 没凑成的名次 "
        "| 4★ / 5★ | 觉醒 | 代表 |\n|---|---|---|---|---|---|---|---|---|---|"
    )

    def mean(mask: np.ndarray) -> str:
        return f"{place[mask].mean():.2f}" if mask.any() else "–"

    rows, small = [], 0.0
    for g, (_, rep) in enumerate(groups):
        on = mine == g
        if on.mean() < 0.01:
            small += on.mean()
            continue
        one = policies[rep]
        target, levels = one.targets[0], one.levels
        stars = [cards.star[c] for c, _ in target]
        awake = sum(cards.awake(c) for c, _ in target)
        pace = f"转向 {one.switch}，升 5/6/7 级 {levels[3]}/{levels[4]}/{levels[5]}"
        rows.append(
            (
                -on.mean(),
                f"| {on.mean():.1%} | {mean(on)} | {(place[on] <= half).mean():.0%} | {made[on].mean():.0%} "
                f"| {(when[on] <= 11).mean():.0%} / {(when[on] <= 14).mean():.0%} | {mean(on & made)} "
                f"| {mean(on & ~made)} | {stars.count(4)} / {stars.count(5)} | {awake} "
                f"| {world.show(target)}（{pace}） |",
            )
        )
    for _, line in sorted(rows):
        print(line)
    print(f"\n不到 1% 的 {len(groups) - len(rows)} 套，合计 {small:.1%} 的玩家。")


def core_table(
    world: World, seeds: list[int], metas: list[Meta], meta: Meta, rivals: tuple[list[int], np.ndarray]
) -> None:
    """各种子存下来的核心牌：哪些在自己的环境里站得住、几个种子都找到了、放进合并的环境里名次怎样。"""
    cards = world.cards
    found: dict[str, list[tuple[float, int, Policy]]] = defaultdict(list)
    for seed, one in zip(seeds, metas, strict=True):
        for key, (i, score) in one.cores.items():
            if score >= 0.5:
                found[key].append((score, seed, one.pool[i]))
    if not found:
        return
    best = {key: max(got, key=lambda item: item[:2]) for key, got in found.items()}
    scores = meta.rank([policy for _, _, policy in best.values()], 600, rivals)
    order = sorted(zip(best, scores, strict=True), key=lambda item: item[1][1])
    counts = Counter(len(got) for got in found.values())
    each = "、".join(
        f"种子 {seed} {len(one.cores)} / {sum(score >= 0.5 for _, score in one.cores.values())}"
        for seed, one in zip(seeds, metas, strict=True)
    )
    print(
        "\n**核心牌**：主目标里星级最高的两张角色算一种核心牌，每种留在自己种子的环境里名次得分最好的打法。"
        f"各种子存下的种数 / 其中名次得分到 0.5 的：{each}。"
    )
    spread = "，".join(f"{n} 个种子都有的 {counts[n]} 种" for n in sorted(counts, reverse=True))
    print(f"\n名次得分到 0.5 的一共 {len(found)} 种核心牌：{spread}。")
    good = [(key, row) for key, row in order if row[1] < (meta.players + 1) / 2]
    by_system: Counter[str] = Counter(world.system(best[key][2].targets[0]) for key, _ in good)
    print(
        f"每种取得分最好的那个放进合并的环境里再量（各 600 局）：名次好于平均的 {len(good)} 种，"
        f"按体系：{'，'.join(f'{name} {n}' for name, n in by_system.most_common())}。前 40 种：\n"
    )
    print("| 核心牌 | 体系 | 星级 | 找到它的种子 | 名次 | 进前一半 | 主目标 |\n|---|---|---|---|---|---|---|")
    for key, row in order[:40]:
        target = best[key][2].targets[0]
        name = "+".join(cards.name(world.index[i]) for i in key.split("+"))
        where = "、".join(str(seed) for _, seed, _ in sorted(found[key], key=lambda item: item[1]))
        print(
            f"| {name} | {world.system(target)} | {world.tier(target)} | {where} | {row[1]:.2f} | {row[2]:.0%} "
            f"| {world.show(target)} |"
        )


def report(seeds: list[int], out: Path, games: int, settle: int) -> None:
    states = [read(state_path(out, seed)) for seed in seeds]
    world = World(1)
    cards, eco = world.cards, world.eco
    metas = [restore(world, state) for state in states]
    meta = merged(world, metas)
    players = meta.players
    half = players // 2
    chosen, before = meta.rivals(meta.average())
    weights = settled(meta, chosen, before, settle)
    meta.mix = np.zeros(len(meta.pool))
    meta.mix[chosen] = weights
    meta.total = meta.mix.copy()
    names = "、".join(map(str, seeds))
    print(f"\n## 整局模拟：{players} 人，种子 {names}\n")
    for seed, state in zip(seeds, states, strict=True):
        recent = "、".join(f"{top:.3f}" for top in state["tops"][-5:])
        print(
            f"种子 {seed} 演化了 {len(state['tops'])} 轮、{state['seconds'] / 60:.0f} 分钟；"
            f"最近几轮新打法最好的名次得分 {recent}（0.5 是环境的平均，越接近越收敛）。"
        )
    print(
        f"\n最近七八轮平均的环境{'（几个种子各占一份）' if len(seeds) > 1 else ''}里 {len(chosen)} 种打法"
        f"（按权重折算 {1 / (weights**2).sum():.0f} 种），"
        f"占比最大的一种 {weights.max():.1%}。出报告前全部打法按名次再调了 {settle} 步"
        f"（占比一共挪动了 {np.abs(weights - before).sum() / 2:.0%}）。下面都是按这个环境打 {games} 局的统计。"
    )
    engine = cards.engine
    seats, rounds, first, snaps = (
        np.asarray(x)
        for x in engine.matches(
            world.rules, [meta.pool[i].row for i in chosen], [float(w) for w in weights], games, players, MARKS, 1
        )
    )
    place = seats[:, :, 1]
    multiple, fixed, each = eco.damage
    low, high = np.quantile(rounds, [0.1, 0.9])
    print(
        f"\n规则：初始生命 {eco.life}；输一场扣 回合数 × {multiple:g} + {fixed:g} + 对方存活的角色数 × {each:g}；"
        f"牌库 {players} 人共用，备战席 {BENCH} 格。\n"
    )
    print(f"- 决出冠军的回合：平均 {rounds.mean():.1f}，八成的对局在第 {low:.0f}–{high:.0f} 回合。")
    low, high = np.quantile(first, [0.1, 0.9])
    print(f"- 第一个人出局的回合：平均 {first.mean():.1f}，八成的对局在第 {low:.0f}–{high:.0f} 回合。")
    print(f"- 打满 {MAX_ROUND} 回合还没结束的：{(rounds >= MAX_ROUND).mean():.1%}。")
    print(f"- 想要的牌在牌库里一张不剩：平均每人每局有 {seats[:, :, 3].mean():.1f} 个回合遇到。")
    print("\n**各名次**\n\n| 名次 | 平均打到第几回合 |\n|---|---|")
    for k in range(1, players + 1):
        print(f"| {k} | {seats[:, :, 2][place == k].mean():.1f} |")

    alive = snaps[:, :, :, MAX_UNITS * 2] > 0  # (局, 人, 档)
    units = snaps[:, :, :, : MAX_UNITS * 2].reshape(games, players, len(MARKS), MAX_UNITS, 2)
    star = np.array([*cards.star, 0])  # 最后一格给 -1（空位）用
    awake = np.array([*(cards.awake(k) for k in range(len(cards.ids))), False])
    print("\n**各回合的样子**（只算还活着的玩家）\n")
    print(
        "| 回合 | 还活着 | 等级 | 到 7 级 | 上场人数 | 角色平均星 | 觉醒 | 两张以上 4★、5★ | 手里的金币 "
        "| 已转向目标 | 带财富牌 | 财富累计给的金币 |\n|---|---|---|---|---|---|---|---|---|---|---|---|"
    )
    rich = np.array([*(k in world.wealth for k in range(len(cards.ids))), False])
    for m, mark in enumerate(MARKS):
        on = alive[:, :, m]
        if not on.any():
            continue
        chars = units[:, :, m, :, 0][on]
        count = (chars >= 0).sum(axis=1)
        level, gold, goal, earned = (snaps[:, :, m, MAX_UNITS * 2 + k][on] for k in range(4))
        print(
            f"| {mark} | {on.mean():.0%} | {level.mean():.1f} | {(level >= 7).mean():.0%} | {count.mean():.1f} "
            f"| {(star[chars].sum(axis=1) / np.maximum(count, 1)).mean():.1f} | {awake[chars].sum(axis=1).mean():.2f} "
            f"| {((star[chars] >= 4).sum(axis=1) >= 2).mean():.0%} | {gold.mean():.0f} | {(goal >= 0).mean():.0%} "
            f"| {rich[units[:, :, m][on].reshape(on.sum(), -1)].any(axis=1).mean():.0%} | {earned.mean():.1f} |"
        )

    # 出场率：每个回合档，还活着的玩家里上场带这张牌的比例；名次是第 14 回合带它的玩家的
    width = len(cards.ids)
    usage = np.zeros((len(MARKS), width))
    for m in range(len(MARKS)):
        on = alive[:, :, m]
        if not on.any():
            continue
        cells = units[:, :, m][on].reshape(on.sum(), -1)
        for k in range(cells.shape[1]):
            hit = cells[:, k]
            np.add.at(usage[m], hit[hit >= 0], 1)  # 同一套里带两张的算两次
        usage[m] /= max(1, on.sum())
    at = MARKS.index(14)
    held: dict[int, list[int]] = defaultdict(list)
    for g, p in zip(*np.nonzero(alive[:, :, at]), strict=True):
        for k in {int(k) for k in units[g, p, at].ravel() if k >= 0}:
            held[cards.base[k]].append(int(place[g, p]))
    usual = place[alive[:, :, at]].mean()
    head = " | ".join(f"第 {t}" for t in MARKS)
    for kind, title in (("character", "角色的出场率（普通 / 觉醒）"), ("equipment", "装备的出场率")):
        print(f"\n**{title}**：各回合还活着的玩家里上场带它的比例，只列有一档到 3% 的；")
        print(f"名次是第 14 回合带它的玩家最后的平均名次（第 14 回合还活着的玩家平均是 {usual:.2f}，越小越好）\n")
        print(f"| 卡 | 星 | {head} | 名次 | 进前一半 |\n|---|---|{'---|' * (len(MARKS) + 2)}")
        rows = []
        for k in range(width):
            if cards.base[k] != k or cards.kind[k] != kind:
                continue
            twin = cards.twin[k]
            both = [(usage[m, k], usage[m, twin] if twin >= 0 else 0.0) for m in range(len(MARKS))]
            if max(a + b for a, b in both) >= 0.03:
                rows.append((k, both))
        for k, both in sorted(rows, key=lambda row: (cards.star[row[0]], -sum(a + b for a, b in row[1]))):
            shown = " | ".join(f"{a:.0%} / {b:.0%}" if kind == "character" else f"{a:.0%}" for a, b in both)
            got = held.get(k, [])
            tail = (
                f"{np.mean(got):.2f} | {np.mean([p <= half for p in got]):.0%}" if len(got) >= games // 100 else "– | –"
            )
            print(f"| {cards.name(k)} | {cards.star[k]} | {shown} | {tail} |")

    fielded(world, units, alive, place)

    # 财富：带着财富牌打到第 14 回合的玩家，和一局下来财富给的金币
    last = alive.sum(axis=2) - 1  # 每回合都打，活着的档是连着的
    got = np.array([[snaps[g, p, max(0, last[g, p]), MAX_UNITS * 2 + 3] for p in range(players)] for g in range(games)])
    got = np.where(last >= 0, got, 0)
    parts = [
        f"{least} 以上的占 {(got >= least).mean():.0%}（平均名次 {place[got >= least].mean():.2f}）"
        for least in (20, 50)
        if (got >= least).any()
    ]
    print(
        f"\n**财富**：一局下来每个玩家平均从财富拿到 {got.mean():.1f} 金币（按各人最后一个还活着的回合档）"
        + "".join(f"；拿到 {part}" for part in parts)
        + "。"
    )

    # 协战装在谁身上
    assist = [k for k in range(width) if "协战" in world.tags[k]]
    hosts: Counter[str] = Counter()
    on = alive[:, :, at]
    for c, e in units[:, :, at][on].reshape(-1, 2):
        if c >= 0 and (c in assist or e in assist):
            hosts[cards.name(int(c)) + (f"+{cards.name(int(e))}" if e >= 0 else "")] += 1
    print(f"\n**协战在谁身上**（第 14 回合，平均每个玩家有 {sum(hosts.values()) / max(1, on.sum()):.2f} 个）\n")
    for name, n in hosts.most_common(8):
        print(f"- {name}：{n / max(1, on.sum()):.2f}")

    # 各类玩法：按实际上场的阵容分（各人最后一个还活着的回合档），经济看打法的参数
    kinds: dict[Lineup, tuple[str, str]] = {}

    def played(snap: np.ndarray) -> tuple[str, str]:
        lineup = tuple((int(c), int(e)) for c, e in snap[: MAX_UNITS * 2].reshape(MAX_UNITS, 2) if c >= 0)
        if lineup not in kinds:
            kinds[lineup] = world.kind(lineup)
        return kinds[lineup]

    by_cell: dict[Cell, list[int]] = defaultdict(list)
    cell_of = {i: world.cell(meta.pool[i]) for i in chosen}
    for g in range(games):
        for p in range(players):
            if last[g, p] >= 0:
                style = cell_of[chosen[seats[g, p, 0]]][2]
                by_cell[(*played(snaps[g, p, last[g, p]]), style)].append(int(place[g, p]))
    count = sum(len(got) for got in by_cell.values())
    share = {cell: len(got) / count for cell, got in by_cell.items()}
    print(
        "\n**环境里各类玩法的占比和名次**：按实际上场的阵容分（各人最后一个还活着的回合档），占比到 1% 的\n\n"
        "| 体系 | 星级 | 经济 | 占比 | 平均名次 | 进前一半 |\n|---|---|---|---|---|---|"
    )
    for cell, got in sorted(by_cell.items(), key=lambda item: -len(item[1])):
        if share[cell] >= 0.01:
            print(
                f"| {' | '.join(cell)} | {share[cell]:.1%} | {np.mean(got):.2f} "
                f"| {np.mean([p <= half for p in got]):.0%} |"
            )
    for axis, title in enumerate(("体系", "星级", "经济")):
        grouped: dict[str, list[int]] = defaultdict(list)
        for cell, got in by_cell.items():
            grouped[cell[axis]] += got
        parts = [
            f"{name} {len(got) / count:.0%}（名次 {np.mean(got):.2f}）"
            for name, got in sorted(grouped.items(), key=lambda item: -len(item[1]))
        ]
        print(f"\n按{title}合计：{'，'.join(parts)}。")

    # 不要求是主体系：实际上场的阵容里带两张以上某个体系的牌，名次怎么样
    carrying: dict[str, list[int]] = defaultdict(list)
    for g in range(games):
        for p in range(players):
            if last[g, p] >= 0:
                cells = snaps[g, p, last[g, p]][: MAX_UNITS * 2]
                tags = Counter(tag for k in cells if k >= 0 for tag in world.tags[k])
                for name, n in tags.items():
                    if n >= 2:
                        carrying[name].append(int(place[g, p]))
    parts = [
        f"{name} {len(carrying[name]) / count:.0%}（名次 {np.mean(carrying[name]):.2f}）"
        for name in world.systems[:-1]
        if carrying[name]
    ]
    print(f"\n上场的阵容里带两张以上这类牌的（一套阵容可以算进好几类）：{'，'.join(parts)}。")

    # 每一类玩法的代表：放进环境里量名次；8 个人各抽一种对打，看名次和实际上场的是不是这一类
    holders = sorted(meta.elites.items(), key=lambda item: (world.systems.index(item[0][0]), item[0][1:]))
    elites = [meta.pool[i] for _, i in holders]
    in_meta = meta.rank(elites, 2000, (chosen, weights))
    own_seats, _, _, own_snaps = (
        np.asarray(x)
        for x in engine.matches(world.rules, [p.row for p in elites], [1.0] * len(elites), games, players, MARKS, 2)
    )
    own_last = (own_snaps[:, :, :, MAX_UNITS * 2] > 0).sum(axis=2) - 1
    tally = [Counter() for _ in elites]
    for g in range(games):
        for p in range(players):
            k, top = int(own_seats[g, p, 0]), bool(own_seats[g, p, 1] <= half)
            true = own_last[g, p] >= 0 and played(own_snaps[g, p, own_last[g, p]])[0] == holders[k][0][0]
            tally[k] += Counter(n=1, top=top, true=true, true_top=true and top)
    total = len(world.systems) * len(TIERS) * len(STYLES)
    print(f"\n**每一类玩法的代表**：{total} 类里 {len(holders)} 类有（主目标和备选都属于这一类的打法里最好的）。")
    print(
        '"各玩各的"是 8 个人从这些代表里各抽一种；"真的在玩"是其中实际上场的阵容属于这个体系的对局占多少，'
        '"玩成了"是这些对局里进前一半的比例。'
    )
    print(
        f"真的在玩不到一半的是凑不出来；玩成了到 {PLAYABLE:.0%} 算可玩，不到 {UNPLAYABLE:.0%} 算玩不了"
        "（可能只是写死的买牌、上场规则不会玩）。\n"
    )
    print(
        "| 体系 | 星级 | 经济 | 环境里：名次 | 进前一半 | 各玩各的：进前一半 | 真的在玩 | 玩成了 | 判断 |\n"
        "|---|---|---|---|---|---|---|---|---|"
    )
    counts: Counter[str] = Counter()
    rows = []
    for (cell, i), a, s in zip(holders, in_meta, tally, strict=True):
        real = s["true"] / max(1, s["n"])
        made = s["true_top"] / max(1, s["true"])
        word = "凑不出来" if real < 0.5 else "可玩" if made >= PLAYABLE else "玩不了" if made < UNPLAYABLE else "偏弱"
        counts[word] += 1
        rows.append((cell, i, real, made))
        print(
            f"| {' | '.join(cell)} | {a[1]:.2f} | {a[2]:.0%} | {s['top'] / max(1, s['n']):.0%} "
            f"| {real:.0%} | {made:.0%} | {word} |"
        )
    print(f"\n合计：{'，'.join(f'{word} {n} 类' for word, n in counts.most_common())}。")
    for name in world.systems:
        got = [(made, cell, i) for cell, i, real, made in rows if cell[0] == name and real >= 0.5]
        if got:
            made, cell, i = max(got)
            print(f"\n- **{name}**里最好的（{cell[1]}，{cell[2]}；玩成了 {made:.0%}）\n{world.describe(meta.pool[i])}")
        else:
            print(f"\n- **{name}**：没有凑得出来的代表")

    archetypes(world, [meta.pool[i] for i in chosen], weights, seats, units, alive)
    core_table(world, seeds, metas, meta, (chosen, weights))

    print("\n**环境里占比最大的打法**\n")
    for k in np.argsort(-weights)[:5]:
        print(f"- {weights[k]:.1%}（{'，'.join(cell_of[chosen[k]])}）\n{world.describe(meta.pool[chosen[k]])}")


# ---- 定点检查 ----


def check(seeds: list[int], out: Path, change: Path, names: list[str], top: int, games: int, settle: int) -> None:
    """改几张卡的数据，打法和环境都不动，看带这些牌的打法名次得分变多少。几分钟就有结果，
    用来在跑完整的一轮之前估一处改动的轻重；打法没有重新适应，演化之后不会变这么多。"""
    changed = json.loads(change.read_text())
    world = World(1)
    meta = merged(world, [restore(world, read(state_path(out, seed))) for seed in seeds])
    chosen, weights = meta.rivals(meta.average())
    weights = settled(meta, chosen, weights, settle)
    cards = world.cards
    wanted = names or [card["id"] for card in changed]
    missing = [name for name in wanted if name not in world.index]
    if missing:
        sys.exit(f"没有这些卡：{'、'.join(missing)}")

    def carried(policy: Policy) -> set[str]:
        held = {cards.ids[cards.base[k]] for target in policy.targets for unit in target for k in unit if k >= 0}
        return held & set(wanted)

    rivals = [meta.pool[i] for i in chosen]
    has = [carried(policy) for policy in rivals]
    order = np.argsort(-weights)
    picked = [int(k) for k in order if has[k]][:top]
    others = [int(k) for k in order if not has[k]][:top]
    if not picked:
        sys.exit("环境里没有带这些牌的打法")
    # 改过的卡可能让卡的编号变了，打法按 id 搬到改过的那套卡里
    other = World(1, changed)
    moved = Meta(other, meta.players)
    moved.add([unpack(other, pack(world, policy)) for policy in rivals])
    tested = picked + others
    before = meta.rank([rivals[k] for k in tested], games, (chosen, weights))[:, 0]
    after = moved.rank([moved.pool[k] for k in tested], games, (list(range(len(rivals))), weights))[:, 0]
    share = weights[tested]

    def row(title: str, mask: np.ndarray) -> str:
        if not mask.any():
            return f"| {title} | 0 | – | – | – | – |"
        a, b = (float(np.average(x[mask], weights=share[mask])) for x in (before, after))
        return f"| {title} | {mask.sum()} | {share[mask].sum():.1%} | {a:.3f} | {b:.3f} | {b - a:+.3f} |"

    names_changed = "、".join(cards.name(world.index[card["id"]]) for card in changed)
    print(f"\n## 定点检查：改 {names_changed}（种子 {'、'.join(map(str, seeds))} 的环境）\n")
    print(
        f"环境和打法都不动，只换数据；取带这些牌、占比最大的 {len(picked)} 种打法，各打 {games} 局。"
        "名次得分 0.5 是环境的平均；打法没有重新适应，演化之后不会变这么多。\n"
    )
    print("| 打法 | 种数 | 占环境 | 改之前 | 改之后 | 变化 |\n|---|---|---|---|---|---|")
    is_picked = np.arange(len(tested)) < len(picked)
    print(row("带其中任何一张的", is_picked))
    for name in wanted:
        mask = np.array([name in has[k] for k in tested])
        print(row(f"带{cards.name(world.index[name])}的", mask))
    for system in world.systems:
        mask = np.array([world.cell(rivals[k])[0] == system for k in tested])
        if mask.any():
            print(row(f"{system}（带不带都算）", mask))
    print(row("一张都不带的", ~is_picked))


SYSTEM_IDS = {
    "腐蚀": "corrode",
    "盾": "shield",
    "狂暴": "rage",
    "集结": "rally",
    "振奋支援": "inspire",
    "协战": "assist",
    "致命": "lethal",
    "大": "big",
    "混搭": "mixed",
}
"""对手库里主体系的 id（分法同报告，见 SYSTEMS）"""
LIBRARY = Path(__file__).resolve().parents[3] / "data" / "opponents.json"


def code(world: World, units: np.ndarray) -> str:
    """阵容码，用英文 id 写（觉醒牌是原卡的 id 加 *）。"""
    ids = world.cards.ids

    def one(k: int) -> str:
        return ids[k].removesuffix("_awakened") + "*" if ids[k].endswith("_awakened") else ids[k]

    return " / ".join(one(int(c)) + (f"+{one(int(e))}" if e >= 0 else "") for c, e in units if c >= 0)


def opponents(seeds: list[int], out: Path, games: int, settle: int, each: int, band: tuple[float, float]) -> None:
    """导出冒险模式的对手库：按定下来的环境打 games 局，每个回合都记阵容；
    每个回合里按"对这个回合全体的胜率"排，取 band 这一段（比中间略弱）的阵容，各体系轮着取，一共 each 套。
    档就是模拟里的回合数。同一批角色只留出现最多的那一套。"""
    world = World(1)
    meta = merged(world, [restore(world, read(state_path(out, seed))) for seed in seeds])
    players = meta.players
    chosen, before = meta.rivals(meta.average())
    weights = settled(meta, chosen, before, settle)
    marks = tuple(range(1, 21))
    engine = world.cards.engine
    snaps = np.asarray(
        engine.matches(
            world.rules, [meta.pool[i].row for i in chosen], [float(w) for w in weights], games, players, marks, 1
        )[3]
    )
    rng = np.random.default_rng(1)
    library: list[dict] = []
    print("| 档 | 活着的 | 不同的阵容 | 取了 | 胜率的范围 | 各体系 |\n|---|---|---|---|---|---|")
    for m, mark in enumerate(marks):
        cells = snaps[:, :, m]
        alive = cells[:, :, MAX_UNITS * 2] > 0
        field = cells[alive][:, : MAX_UNITS * 2]
        field = field[(field[:, 0] >= 0)]
        if len(field) < 50:
            continue
        unique, first, count = np.unique(field, axis=0, return_index=True, return_counts=True)
        shaped = np.ascontiguousarray(unique.reshape(len(unique), MAX_UNITS, 2).astype(np.int32))
        rivals = np.ascontiguousarray(
            field[rng.choice(len(field), size=min(400, len(field)), replace=False)]
            .reshape(-1, MAX_UNITS, 2)
            .astype(np.int32)
        )
        score = np.asarray(engine.cross(shaped, rivals)).mean(axis=1)
        low, high = np.quantile(np.repeat(score, count), band)
        groups: dict[str, list[int]] = defaultdict(list)
        seen: set[tuple[int, ...]] = set()
        for i in np.argsort(-count, kind="stable"):
            chars = tuple(sorted(int(c) for c in shaped[i, :, 0] if c >= 0))
            if not low <= score[i] <= high or chars in seen:
                continue
            seen.add(chars)
            lineup = tuple((int(c), int(e)) for c, e in shaped[i] if c >= 0)
            groups[SYSTEM_IDS[world.system(lineup)]].append(int(i))
        picked: list[tuple[str, int]] = []
        depth = 0
        while len(picked) < each and any(len(group) > depth for group in groups.values()):
            for name in sorted(groups, key=lambda name: -len(groups[name])):
                if len(groups[name]) > depth and len(picked) < each:
                    picked.append((name, groups[name][depth]))
            depth += 1
        for name, i in picked:
            library.append({"code": code(world, shaped[i]), "tier": mark, "system": name})
        kinds = Counter(name for name, _ in picked)
        print(
            f"| {mark} | {len(field)} | {len(unique)} | {len(picked)} | {low:.0%}–{high:.0%} "
            f"| {'、'.join(f'{name} {n}' for name, n in kinds.most_common())} |"
        )
    LIBRARY.write_text(
        "[\n" + ",\n".join(json.dumps(item, ensure_ascii=False) for item in library) + "\n]\n", encoding="utf-8"
    )
    print(f"\n{len(library)} 套，写到 {LIBRARY}")


def main() -> None:
    parser = argparse.ArgumentParser(description="整局模拟：按名次演化打法，看各类玩法玩不玩得了")
    parser.add_argument("command", choices=["run", "report", "check", "opponents"])
    parser.add_argument("--minutes", type=float, default=10, help="run：最多跑多久")
    parser.add_argument("--threads", type=int, default=max(1, (os.cpu_count() or 2) // 2), help="默认一半核心")
    parser.add_argument("--seed", type=int, nargs="+", default=[1], help="report、check 可以给几个，合在一起")
    parser.add_argument("--fresh", action="store_true", help="run：不接着上次的，从头来")
    parser.add_argument("--out", type=Path, default=OUT, help="存盘的目录")
    parser.add_argument("--batch", type=int, help="run：每一轮三种造法各造多少种，默认是线程数的 16 倍")
    parser.add_argument("--players", type=int, default=8, help="run：一局几个人")
    parser.add_argument(
        "--start",
        type=Path,
        nargs="*",
        default=[],
        help="run：从头来时把这些存盘目录（或 best 文件）里的打法也放进开局",
    )
    parser.add_argument("--games", type=int, default=20000, help="report：打多少局来统计")
    parser.add_argument("--settle", type=int, default=6, help="report、check：先让全部打法按名次再调几步")
    parser.add_argument("--change", type=Path, help="check：改过的卡（整张卡的数组，同 balance/trial.json）")
    parser.add_argument("--cards", default="", help="check：看带哪些牌的打法（id，逗号分隔），默认是改过的卡")
    parser.add_argument("--each", type=int, default=30, help="opponents：每一档留多少套")
    parser.add_argument("--low", type=float, default=0.3, help="opponents：取这个回合胜率分布里从这里")
    parser.add_argument("--high", type=float, default=0.55, help="opponents：到这里的阵容")
    parser.add_argument("--top", type=int, default=200, help="check：取占比最大的多少种打法")
    args = parser.parse_args()
    os.environ["RAYON_NUM_THREADS"] = str(args.threads)
    if args.command == "run":
        batch = args.batch or 16 * args.threads
        run(args.minutes, args.seed[0], args.fresh, args.out, batch, args.players, args.start)
    elif args.command == "report":
        report(args.seed, args.out, args.games, args.settle)
    elif args.command == "opponents":
        opponents(args.seed, args.out, min(args.games, 3000), args.settle, args.each, (args.low, args.high))
    elif args.change is None:
        parser.error("check 要用 --change 给出改过的卡")
    else:
        names = [name for name in args.cards.split(",") if name]
        check(args.seed, args.out, args.change, names, args.top, min(args.games, 600), args.settle)


if __name__ == "__main__":
    main()
