import shutil
from pathlib import Path

import pytest

from autochess_tools import talents
from autochess_tools.sim import godot_path

needs_godot = pytest.mark.skipif(
    not Path(godot_path()).exists() and shutil.which(godot_path()) is None, reason="找不到 Godot"
)


@needs_godot
def test_talent_workbook_is_current() -> None:
    """天赋的实装表和按 data/talents.json、翻译表现算的一样（改了要重跑 just talents）。

    说明由游戏里的 TalentDB.desc 填。
    """
    assert talents.read() == talents.rows()


@needs_godot
def test_descs_are_filled() -> None:
    """每条天赋都有说明，占位符都填上了（填法的细节在 Godot 的测试里）。"""
    descs = talents.descs()
    assert list(descs) == [t["id"] for t in talents.talents()]
    assert [tid for tid, text in descs.items() if not text or "{" in text or "}" in text] == []
