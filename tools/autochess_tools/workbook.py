"""卡牌设计表 docs/design/card-workbook.xlsx 里由正式数据生成的几页：

- "角色""装备"：已实现的卡，一卡一行，数值和文字从 data/cards.json 和翻译表来（特殊技能是卡面的写法）；
  "卡图"按 assets/cards/<id>.png 有没有填。整页重写，只保留手写的列（NOTES：备注、装备的来源角色，按 id 带过去）
  和分隔行下面的新设计（原样留着）。
- "出场率"：一份整局模拟报告（just balance lobby report 的输出）里"每张牌上过场的玩家"那张表，一卡一行。

用法（在 tools/ 下，需要依赖组 balance 里的 openpyxl）：
  uv run --group balance python -m autochess_tools.workbook [设计表.xlsx] [整局模拟的报告.md]

改了 data/cards.json、翻译表里的卡名或卡图之后重跑；测试会核对表和现算的一样。
"觉醒"页由 just awaken 写，"说明""词条"两页是手写的。
"""

import sys
from pathlib import Path

import openpyxl
from openpyxl.comments import Comment
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.worksheet.worksheet import Worksheet

from autochess_tools import awaken, data
from autochess_tools.balance import sheet as trial

WORKBOOK = data.REPO / "docs" / "design" / "card-workbook.xlsx"
REPORT = data.REPO / "docs" / "design" / "lobby-report-2026-11-29.md"
SHEETS = {"character": "角色", "equipment": "装备"}
USAGE = "出场率"
DONE = "已实现"
DIVIDER = '↓ 新设计：从下一行开始填写，状态填"设计中"'
NOTES = ("来源角色", "备注")
"""手写的列，重写时按 id 带过去"""
WIDTHS = {
    "状态": 10,
    "序号": 7,
    "id": 20,
    "名称": 12,
    "类型": 6,
    "星级": 6,
    "种族": 14,
    "战斗力": 7,
    "时机-1": 10,
    "时机-2": 8,
    "基础技能-1": 18,
    "基础技能-2": 18,
    "特殊技能": 44,
    "来源角色": 10,
    "卡图": 6,
    "备注": 60,
}
USAGE_COLUMNS = (
    "上场率",
    "名次",
    "进前一半",
    "普通版上场率",
    "普通版名次",
    "觉醒版上场率",
    "觉醒版名次",
    "后期上场率",
    "后期名次",
)
"""报告里那张表的列（角色）；装备没有普通版、觉醒版四列"""
USAGE_MARK = "**每张牌上过场的玩家**"
HEAD_FILL = PatternFill("solid", fgColor="D9D9D9")
DONE_FILL = PatternFill("solid", fgColor="E2EFDA")
DIVIDER_FILL = PatternFill("solid", fgColor="FFF2CC")
WRAP = Alignment(wrap_text=True, vertical="top")


def columns(kind: str) -> list[str]:
    """一页的表头。角色有种族，装备有来源角色。"""
    middle = ["种族"] if kind == "character" else []
    source = ["来源角色"] if kind == "equipment" else []
    return [
        *("状态", "序号", "id", "名称", "星级"),
        *middle,
        *("战斗力", "时机-1", "时机-2", "基础技能-1", "基础技能-2", "特殊技能"),
        *source,
        *("卡图", "备注"),
    ]


def card_row(card: data.Card) -> dict[str, str | int | None]:
    """一张已实现的卡在表里的一行（不含手写的列）。"""
    texts = data.texts()
    art = (data.REPO / "assets" / "cards" / f"{card['id']}.png").exists()
    return {
        "状态": DONE,
        "序号": card["no"],
        "id": card["id"],
        "名称": data.name(card["id"]),
        "星级": card["star"],
        "种族": "、".join(texts[f"race.{race}"] for race in card.get("races", [])) or None,
        "战斗力": card.get("strength"),
        "时机-1": trial.show_timing(card.get("timing_1")),
        "时机-2": trial.show_timing(card.get("timing_2")),
        "基础技能-1": trial.show_skills(card.get("skills_1")),
        "基础技能-2": trial.show_skills(card.get("skills_2")),
        "特殊技能": awaken.special_text(card.get("special_skills")) or None,
        "卡图": "有" if art else None,
    }


def card_rows(kind: str) -> list[dict[str, str | int | None]]:
    return [card_row(data.cards()[card_id]) for card_id in data.ids(kind)]


def usage_rows(report: Path) -> list[dict[str, str | int | float | None]]:
    """报告里"每张牌上过场的玩家"的两张表，按正式数据的顺序一卡一行；百分比写成数（65.0），没有的是 None。"""
    ids = {data.name(card_id): card_id for card_id in data.cards()}
    lines = report.read_text(encoding="utf-8").split(USAGE_MARK, 1)[1].splitlines()
    found: dict[str, list[float | None]] = {}
    for line in lines:
        cells = [cell.strip() for cell in line.strip("|").split("|")]
        if line.startswith("## "):
            break
        if not line.startswith("|") or cells[0] not in ids:
            continue
        values = [None if cell == "–" else float(cell.rstrip("%")) for cell in cells[2:]]
        if len(values) < len(USAGE_COLUMNS):  # 装备：中间没有普通版、觉醒版四列
            values = [*values[:3], None, None, None, None, *values[3:]]
        found[ids[cells[0]]] = values
    rows = []
    for card_id, card in data.cards().items():
        row = {"序号": card["no"], "id": card_id, "名称": data.name(card_id)}
        row |= {"类型": SHEETS[card["type"]], "星级": card["star"]}
        rows.append(row | dict(zip(USAGE_COLUMNS, found[card_id], strict=True)))
    return rows


def read(sheet: Worksheet) -> list[dict]:
    """一页读成一行一个字典（按表头），空行不要。"""
    head = [cell.value for cell in sheet[1]]
    rows = (dict(zip(head, values, strict=False)) for values in sheet.iter_rows(min_row=2, values_only=True))
    return [row for row in rows if any(value is not None for value in row.values())]


def replace(book: openpyxl.Workbook, title: str, head: list[str]) -> Worksheet:
    """在原来的位置换一张空的页，写好表头。"""
    index = book.sheetnames.index(title) if title in book.sheetnames else len(book.sheetnames)
    if title in book.sheetnames:
        del book[title]
    sheet = book.create_sheet(title, index)
    sheet.append(head)
    for cell in sheet[1]:
        cell.font = Font(bold=True)
        cell.fill = HEAD_FILL
        sheet.column_dimensions[cell.column_letter].width = WIDTHS.get(cell.value, 11)
    return sheet


def write_cards(book: openpyxl.Workbook, kind: str) -> int:
    """重写"角色"或"装备"页，返回分隔行下面留着的新设计有几行。"""
    title, head = SHEETS[kind], columns(kind)
    old = read(book[title]) if title in book.sheetnames else []
    official = set(data.ids(kind))
    notes = {row["id"]: row for row in old if row.get("id") in official}
    designs = [row for row in old if row.get("id") not in official and row.get("状态") != DIVIDER]
    sheet = replace(book, title, head)
    for row in card_rows(kind):
        kept = {name: notes.get(row["id"], {}).get(name) for name in NOTES}
        sheet.append([(row | kept).get(name) for name in head])
        for cell in sheet[sheet.max_row]:
            cell.alignment = WRAP
        sheet.cell(sheet.max_row, 1).fill = DONE_FILL
    sheet.append([DIVIDER])
    for cell in sheet[sheet.max_row]:
        cell.fill = DIVIDER_FILL
    for row in designs:
        sheet.append([row.get(name) for name in head])
        for cell in sheet[sheet.max_row]:
            cell.alignment = WRAP
    note = (
        "已实现的行由脚本从 data/cards.json 生成（just workbook），手改会在下次生成时被盖掉；"
        "备注、来源角色两列和黄色分隔行下面的新设计是手写的，会留着。"
    )
    sheet.cell(1, 1).comment = Comment(note, "workbook")
    sheet.freeze_panes = "E2"
    return len(designs)


def write_usage(book: openpyxl.Workbook, report: Path) -> None:
    head = ["序号", "id", "名称", "类型", "星级", *USAGE_COLUMNS]
    sheet = replace(book, USAGE, head)
    for row in usage_rows(report):
        sheet.append([row[name] for name in head])
    note = (
        f"由脚本从整局模拟的报告 {report.name} 生成（just workbook），不要手改。"
        "上场率：一局里上场带过这张牌（角色含觉醒版）的玩家占比（%）；名次：这些玩家最后的平均名次"
        "（8 人局，全体平均 4.5，不到 200 人的不列）；进前一半：这些玩家进前四的比例（%）；后期：第 11 回合以后。"
        "怎么读、局限见 docs/plans/archive/route-sim.md。"
    )
    sheet.cell(1, 6).comment = Comment(note, "workbook")
    sheet.freeze_panes = "D2"


def write(book_path: Path = WORKBOOK, report: Path = REPORT) -> None:
    book = openpyxl.load_workbook(book_path)
    kept = {SHEETS[kind]: write_cards(book, kind) for kind in SHEETS}
    write_usage(book, report)
    book.save(book_path)
    print(f"{book_path}：" + "，".join(f"“{title}”页留着 {count} 行新设计" for title, count in kept.items()))


if __name__ == "__main__":
    paths = [Path(arg) for arg in sys.argv[1:]]
    write(*(paths + [WORKBOOK, REPORT][len(paths) :]))
