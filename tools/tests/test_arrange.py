"""找摆法：不同的摆法数得对（和 docs/design/levels.md 里虎虎生风的枚举一致）。"""

from autochess_tools.arrange import Cards, boards, lineups


def count(mine: str, slots: int | None) -> int:
    chars, equips = Cards().parse(mine)
    chars, equips = [c for c in chars if c >= 0], [e for e in equips if e >= 0]
    return sum(len(lineups(board)) for board in boards(chars, equips, slots))


def test_counts() -> None:
    hand = "盾卫 / 半精灵人 / 虎人 / 虎人 / +剧毒之牙 / +狮心"
    assert count(hand, 7) == 466  # 可以不全上、装备可以不用
    assert count("盾卫+剧毒之牙 / 半精灵人+狮心 / 虎人 / 虎人", None) == 144  # 全都上：12 种顺序 × 12 种装法
    assert count("士兵 / 士兵 / 淤泥怪 / 淤泥怪", 3) == 12
    assert count("老虎* / 老虎", None) == 2  # 觉醒牌是另一张牌
