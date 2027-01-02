"""卡牌觉醒：三张相同的角色合成一张更强的。这里是"怎么变强"的规则（规则的说明见 docs/design/awakening.md）。

觉醒牌只在这里生成：游戏读的 data/awakened.json 也是它写的（格式同 data/cards.json，一卡一行），
同时写一份特殊技能的文字给 Godot 的测试核对卡面（tests/cases/awakened_texts.json）；
tests/test_awaken.py 核对两个文件和按现在的方案、现在的卡牌现算的一样。

用法（在 tools/ 下）：
  uv run --group balance python -m autochess_tools.awaken [设计表.xlsx] [觉醒方案.json]
按觉醒方案写 data/awakened.json，再把各角色的方案、原版和觉醒后的数值写进设计表的"觉醒"页（整页重写），默认是
docs/design/card-workbook.xlsx 和 data/awaken-templates.json。

觉醒方案：每张角色三个倍数 [战力, 基础技能, 特殊技能]，各是 1（不变）、1.5、2。
- 战力、基础技能的数值乘倍数，四舍五入。
- 特殊技能：带数值的（词条的数值、参数 amount）乘倍数，四舍五入；
  "多结算一次""多触发一轮""额外获得一份"变成两次、两轮、两份（数据里写 times 2）；
  对象"下两位""对方前两位"变成"下三位""对方前三位"（数据里 count 加一；只有一位的不加）。
  后两种没有 1.5 倍，只要不是 1 就加强。
- 不带数值的词条（致命、协战、免疫致命）和没有数值的效果（唤醒、清除、一半、减半、之和）不变。
- 个别数值不按倍数算，写在 OVERRIDES 里；个别范围不加宽，写在 KEEP_RANGE 里；个别多一个时机，写在 EXTRA_TIMINGS 里。
"""

import copy
import json
import sys
from pathlib import Path

from autochess_tools import data

SUFFIX = "_awakened"
SKILLS = {
    "rage": "狂暴",
    "rally": "集结",
    "support": "支援",
    "inspire": "振奋",
    "corrode": "腐蚀",
    "annihilate": "湮灭",
}
COUNTED = ("extra_resolve", "extra_round", "copy_skills")
"""按次数算的效果：觉醒后是两次，数据里写 times（原版不写是 1）；卡面上的 {times} 是翻译表的 times.<效果>.<次数>"""
OVERRIDES = {("clockwork_witch", "equipment_times"): 4, ("vajra_arhat", "sturdy"): 30}
"""不按倍数算的数值：(角色 id, 效果) -> 觉醒后的数（千机魔女 3 倍 → 4 倍，记作特殊技能 ×1.5；
金刚罗汉的坚固 20 → 30，庇护照方案 ×2）"""
KEEP_RANGE = {("rafflesia", "damage_targets"), ("medusa", "clear_skills")}
"""范围不加宽的：(角色 id, 效果)。大王花入场打对方前两位，觉醒只加伤害（10 → 15，特殊技能 ×1.5），还是前两位；
美杜莎女王觉醒多一个清除的时机（EXTRA_TIMINGS），也还是前两位"""
EXTRA_TIMINGS = {("medusa", "clear_skills"): ["on_engage"]}
"""觉醒后特殊技能多出来的时机：(角色 id, 效果) -> 加在原来的时机后面。美杜莎女王的清除从入场变成入场和交战"""
DIMENSIONS = ("战力", "基础技能", "特殊技能")
TEMPLATES = data.REPO / "data" / "awaken-templates.json"
AWAKENED = data.REPO / "data" / "awakened.json"
TEXTS = data.REPO / "tests" / "cases" / "awakened_texts.json"
"""觉醒牌的特殊技能文字（和设计表"觉醒"页的一样），Godot 的测试拿它和卡面文字逐张核对"""
WORKBOOK = Path(__file__).parents[2] / "docs" / "design" / "card-workbook.xlsx"
SHEET = "觉醒"


def scaled(value: int, factor: float) -> int:
    """乘上倍数，四舍五入。"""
    return int(value * factor + 0.5)


def label(rule: list[float]) -> str:
    """觉醒方案的写法：战力 ×2 + 基础技能 ×1.5。"""
    return " + ".join(f"{name} ×{factor:g}" for name, factor in zip(DIMENSIONS, rule, strict=True) if factor != 1)


def awakened(card: data.Card, strength: float = 2, skills: float = 2, special: float = 2) -> data.Card:
    """一张角色的觉醒版（新 id：原 id 加 _awakened）。三个参数是战力、基础技能、特殊技能的倍数。"""
    new = copy.deepcopy(card)
    new["id"] = card["id"] + SUFFIX
    new["strength"] = scaled(card.get("strength", 0), strength)
    for slot in ("skills_1", "skills_2"):
        values = new.get(slot)
        if isinstance(values, dict):
            new[slot] = {skill: scaled(value, skills) for skill, value in values.items()}
    special_skills = new.get("special_skills")
    if special != 1 and isinstance(special_skills, dict):
        for effect, value in special_skills.items():
            if isinstance(value, int):
                special_skills[effect] = OVERRIDES.get((card["id"], effect), scaled(value, special))
            elif effect in COUNTED:
                special_skills[effect] = {**(value or {}), "times": 2}
            elif isinstance(value, dict):
                amount = value.get("amount")
                if isinstance(amount, int):
                    value["amount"] = OVERRIDES.get((card["id"], effect), scaled(amount, special))
                count = value.get("count", 1)
                wider = "target" in value and isinstance(count, int) and count > 1
                if wider and (card["id"], effect) not in KEEP_RANGE:
                    value["count"] = int(count) + 1
                timings = value.get("timings")
                if isinstance(timings, list):
                    value["timings"] = timings + EXTRA_TIMINGS.get((card["id"], effect), [])
    return new


def skill_text(skills) -> str:
    return "、".join(f"{SKILLS[k]}{v}" for k, v in skills.items()) if isinstance(skills, dict) else ""


def special_text(special) -> str:
    """特殊技能的卡面文字，和游戏里的写法（LoadCard.one_skill_text）逐字一致：用同一套翻译 key，
    觉醒牌的由 Godot 的测试拿 TEXTS 核对。"""
    if not isinstance(special, dict):
        return ""
    texts = data.texts()
    parts = []
    for effect, value in special.items():
        params = value if isinstance(value, dict) else {}
        if f"keyword.{effect}" in texts:
            amount = value if isinstance(value, int) else params.get("amount")
            body = texts[f"keyword.{effect}"] + (str(amount) if amount else "")
        else:
            skill = params.get("skill")
            name = texts[f"keyword.{skill}"] if skill else ""
            count = texts[f"count.{params.get('count', 1)}"]
            body = texts[f"effect.{effect}"].format(
                scope=texts.get(f"scope.{params.get('scope')}", "").format(count=count),
                target=texts.get(f"target.{params.get('target')}", "").format(count=count),
                timing=texts.get(f"timing.{params.get('timing')}", ""),
                skill=name,
                skill_value=texts["keyword.any_value"] if skill == "any" else f"{name}值",
                amount=params.get("amount") or "",
                times=texts.get(f"times.{effect}.{params.get('times', 1)}", ""),
            )
        timings = "、".join(texts[f"timing.{t}"] for t in params.get("timings", []))
        parts.append(f"{timings}：{body}" if timings else body)
    return "；".join(parts)


def characters() -> list[data.Card]:
    return [card for card in data.cards().values() if card["type"] == "character"]


def awakened_cards(templates: Path = TEMPLATES) -> list[data.Card]:
    """全部角色的觉醒版，顺序和 data/cards.json 一致。"""
    chosen = json.loads(templates.read_text())
    return [awakened(card, *chosen[card["id"]]) for card in characters()]


def cards_json(cards: list[data.Card]) -> str:
    """写成 data/cards.json 的格式：一卡一行。"""
    return "[\n" + ",\n".join(json.dumps(card, ensure_ascii=False) for card in cards) + "\n]\n"


def texts_json(cards: list[data.Card]) -> str:
    """觉醒牌的特殊技能文字 {id: 文字}，一卡一行；没有特殊技能的是空字符串。"""
    texts = {c["id"]: special_text(c.get("special_skills")) for c in cards}
    lines = (f"{json.dumps(key)}: {json.dumps(text, ensure_ascii=False)}" for key, text in texts.items())
    return "{\n" + ",\n".join(lines) + "\n}\n"


def write_data(templates: Path = TEMPLATES) -> None:
    cards = awakened_cards(templates)
    AWAKENED.write_text(cards_json(cards), encoding="utf-8")
    TEXTS.write_text(texts_json(cards), encoding="utf-8")
    print(f"{AWAKENED.relative_to(data.REPO)}、{TEXTS.relative_to(data.REPO)}：{len(cards)} 张觉醒牌")


def describe(card: data.Card) -> tuple[int, str, str]:
    """一张卡的战力、基础技能、特殊技能（卡面的写法）。"""
    skills = "、".join(text for text in (skill_text(card.get("skills_1")), skill_text(card.get("skills_2"))) if text)
    return card.get("strength", 0), skills, special_text(card.get("special_skills"))


def write_sheet(book_path: Path, templates: Path) -> None:
    import openpyxl
    from openpyxl.comments import Comment
    from openpyxl.styles import Alignment, Font, PatternFill

    texts = data.texts()
    chosen = json.loads(templates.read_text())
    book = openpyxl.load_workbook(book_path)
    if SHEET in book.sheetnames:
        del book[SHEET]
    sheet = book.create_sheet(SHEET, book.sheetnames.index("装备") + 1)
    columns = [
        ("序号", 7),
        ("id", 18),
        ("名称", 12),
        ("星级", 6),
        ("种族", 12),
        ("觉醒方案", 30),
        *((f"{name}倍数", 9) for name in DIMENSIONS),
        ("战斗力", 8),
        ("基础技能", 18),
        ("特殊技能", 44),
        ("觉醒·战斗力", 12),
        ("觉醒·基础技能", 18),
        ("觉醒·特殊技能", 44),
    ]
    sheet.append([name for name, _ in columns])
    wrap = Alignment(wrap_text=True, vertical="top")
    for k, (_, width) in enumerate(columns, 1):
        cell = sheet.cell(1, k)
        cell.font = Font(bold=True)
        cell.fill = PatternFill("solid", fgColor="DDEBF7" if k >= 13 else "F2F2F2")
        sheet.column_dimensions[cell.column_letter].width = width
    for card in characters():
        rule = chosen[card["id"]]
        races = "、".join(texts[f"race.{r}"] for r in card.get("races", []))
        row = [card["no"], card["id"], data.name(card["id"]), card["star"], races, label(rule), *rule]
        sheet.append([*row, *describe(card), *describe(awakened(card, *rule))])
        for cell in sheet[sheet.max_row]:
            cell.alignment = wrap
    note = (
        f"由脚本从 {templates.name} 生成（just awaken），整页重写，不要手改；规则见 docs/design/awakening.md。"
        "三个倍数各是 1（不变）、1.5、2，蓝色表头的三列是觉醒后的数值。"
    )
    sheet.cell(1, 6).comment = Comment(note, "awaken")
    sheet.freeze_panes = "D2"
    book.save(book_path)
    print(f"{book_path}：“{SHEET}”页 {sheet.max_row - 1} 张角色")


if __name__ == "__main__":
    paths = [Path(arg) for arg in sys.argv[1:]]
    book, templates = paths + [WORKBOOK, TEMPLATES][len(paths) :]
    write_data(templates)
    write_sheet(book, templates)
