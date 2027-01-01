"""人机的纸面估算：和 GDScript 的 BotSense 算的一样（同一份数在 tests/versus_bot_tests.gd）。"""

import pytest

from autochess_tools.bots.estimate import worth

KNOWN = [
    ([["tiger", ""], ["soldier", "war_horn"], ["angel", "halo"]], 17.4905),
    (
        [
            ["chanter", "golden_serpent_head"],
            ["yum_kaax", "tiger_tally"],
            ["phantom_blade", "holy_sword"],
            ["knight_king", "general_token"],
        ],
        367.6942,
    ),
    (
        [
            ["dryad_awakened", "clockwork_box"],
            ["spider_lily", "moon_dial"],
            ["archdruid", "sludge_bolt"],
            ["shaman", "golden_bell"],
            ["dream_mushroom", ""],
        ],
        305.9409,
    ),
]


@pytest.mark.parametrize(("lineup", "value"), KNOWN)
def test_worth(lineup: list[list[str]], value: float) -> None:
    assert worth(lineup) == pytest.approx(value, abs=0.001)
