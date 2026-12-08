from autochess_tools import talents


def test_talent_workbook_is_current() -> None:
    """天赋的实装表和按 data/talents.json、翻译表现算的一样（改了要重跑 just talents）。"""
    assert talents.read() == talents.rows()
