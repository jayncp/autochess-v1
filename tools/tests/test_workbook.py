import openpyxl

from autochess_tools import data, workbook


def test_card_sheets_are_current() -> None:
    """设计表"角色""装备"两页已实现的行和按 data/cards.json、翻译表、卡图现算的一样（改了要重跑 just workbook）。"""
    book = openpyxl.load_workbook(workbook.WORKBOOK)
    for kind, title in workbook.SHEETS.items():
        expected = workbook.card_rows(kind)
        rows = [row for row in workbook.read(book[title]) if row["状态"] == workbook.DONE]
        assert [{name: row.get(name) for name in expected[0]} for row in rows] == expected


def test_usage_sheet_is_current() -> None:
    """ "出场率"页和报告里的表一样，每张卡都有一行。"""
    book = openpyxl.load_workbook(workbook.WORKBOOK)
    rows = workbook.read(book[workbook.USAGE])
    assert rows == workbook.usage_rows(workbook.REPORT)
    assert [row["id"] for row in rows] == list(data.cards())
