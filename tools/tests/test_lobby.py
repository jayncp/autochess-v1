"""整局模拟：规则的基本性质、财富给的金币、打钱的起点、存盘。"""

import numpy as np
import pytest

pytest.importorskip("openpyxl")

from autochess_tools.balance.lobby import (  # noqa: E402
    GREEDY,
    MARKS,
    Meta,
    Policy,
    World,
    first_pool,
    read,
    restore,
    state_path,
    write,
)


@pytest.fixture(scope="module")
def world() -> World:
    return World(1)


def cheap(world: World) -> Policy:
    """一套便宜的目标：三张 1★，其中一张要觉醒。"""
    a, b, c = world.chars[1][:3]
    target = ((world.cards.twin[a], -1), (b, world.equips[1][0]), (c, -1))
    return Policy(((a, -1), (b, -1)), (target,), 3, 0, 1, (2, 3, 40, 40, 40, 40), 4)


def matches(world: World, policies: list[Policy], games: int, seed: int = 7) -> tuple[np.ndarray, ...]:
    rows = [p.row for p in policies]
    found = world.cards.engine.matches(world.rules, rows, [1.0] * len(rows), games, 8, MARKS, seed)
    return tuple(np.asarray(x) for x in found)


def test_game_shape(world: World) -> None:
    seats, rounds, first, snaps = matches(world, first_pool(world, 30), 200)
    assert seats.shape == (200, 8, 4) and snaps.shape == (200, 8, len(MARKS), 18)
    # 每局的名次是 1…8 各一个；冠军打到最后一回合；第一个出局的不晚于结束
    assert (np.sort(seats[:, :, 1], axis=1) == np.arange(1, 9)).all()
    assert (seats[:, :, 2].max(axis=1) == rounds).all() and (first <= rounds).all()
    assert 10 < rounds.mean() < 30
    # 上场人数不超过等级给的位置；同一次的结果可以重现
    level, count = snaps[:, :, :, 14], (snaps[:, :, :, 0:14:2] >= 0).sum(axis=3)
    slots = np.array([0, *world.eco.slots])
    assert (count[level > 0] <= slots[level[level > 0]]).all()
    assert (matches(world, first_pool(World(1), 30), 200)[0] == seats).all()


def test_cheap_target_gets_built(world: World) -> None:
    """便宜的目标到第 8 回合大多凑齐了（刷新 2 金币时约 89%），觉醒的那张也合出来了，位置照目标排。"""
    policy = cheap(world)
    seats, _, _, snaps = matches(world, [policy], 50)
    at = MARKS.index(8)
    target = [k for unit in policy.targets[0] for k in unit]
    alive = snaps[:, :, at, 14] > 0
    assert alive.all()
    assert (snaps[:, :, at, :6][alive] == target).all(axis=1).mean() > 0.85
    assert (snaps[:, :, MARKS.index(3), 16] == 0).all()  # 第 3 回合已经转向目标


def test_wealth_pays(world: World) -> None:
    """财富给金币：宝箱怪（入场 1）带头、小精灵带戒指（战前 1），每场至少 2 金币（多买的牌还会再给）。"""
    index = world.index
    lineup = ((index["mimic"], -1), (index["pixie"], index["ring"]))
    rich = Policy(lineup, (lineup,), 40, 0, 1, (40, 40, 40, 40, 40, 40), 4)
    assert world.cell(rich)[2] == "打钱" and world.cell(cheap(world))[2] != "打钱"
    earned = matches(world, [rich], 50)[3][:, :, :, 17]
    at = MARKS.index(8)
    assert (earned[:, :, at] >= 8).mean() > 0.9
    # 不专门打钱的也会拿宝箱怪顶位置，但少得多
    assert matches(world, [cheap(world)], 50)[3][:, :, at, 17].mean() < earned[:, :, at].mean() / 2


def test_greedy_starts(world: World) -> None:
    """打钱的几种起点都造得出来，过渡阵容带两张以上财富牌；"一直带着"的目标阵容里也有财富装备。"""
    for start in GREEDY:
        made = [p for p in (world.greedy_policy(start) for _ in range(20)) if p is not None]
        assert made and all(world.cell(p)[2] == "打钱" for p in made)
        assert all(world.legal(p.early) and world.legal(p.targets[0]) for p in made)
        if start == "一直带着":
            assert all(any(e in world.wealth for _, e in p.targets[0]) for p in made)
    assert sum(world.greedy(p.early) for p in first_pool(World(3), 30, greedy=5)) >= 4 * 5


def test_rank_is_fair(world: World) -> None:
    """环境里只有一种打法时，它的名次得分是 0.5。"""
    meta = Meta(world)
    meta.add([cheap(world)])
    got = meta.rank([cheap(world)], 2000)[0]
    assert abs(got[0] - 0.5) < 0.03 and abs(got[1] - 4.5) < 0.2


def test_grow_and_restore(world: World, tmp_path) -> None:
    world = World(2)
    meta = Meta(world)
    meta.add(first_pool(world, 40))
    top, added, filled = meta.grow(batch=12, keep=10, games=30)
    assert 0 <= top <= 1 and filled == len(meta.elites) > 0
    assert abs(meta.mix.sum() - 1) < 1e-9 and all(world.legal(t) for p in meta.pool for t in (p.early, *p.targets))
    path = state_path(tmp_path, 2)
    write(path, meta, {"tops": [top], "seconds": 1.0})
    again = restore(World(2), read(path))
    assert again.pool == meta.pool and again.elites == meta.elites and np.allclose(again.mix, meta.mix)
