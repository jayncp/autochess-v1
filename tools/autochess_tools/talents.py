"""天赋的实装表 docs/design/talent-workbook.xlsx：由 data/talents.json 和翻译表生成（just talents）。

data/talents.json 为准，这张表只用来看和审：一条天赋一行（编号、名字、类别、阶段、品质、单人、多人、说明、
草稿编号、效果的写法），"说明"页解释各列和效果的写法。整本重写，不要手改；草稿和审核意见在桌面的天赋设计表里。
说明里的数是占位符，由游戏里的 TalentDB.desc 填（跑 cli/talent_descs.gd，要有 Godot），和游戏里显示的是同一个函数。
改了天赋的数据或文字之后重跑；测试会核对表和现算的一样。

用法（在 tools/ 下，需要依赖组 balance 里的 openpyxl）：
  uv run --group balance python -m autochess_tools.talents
"""

import json
import subprocess
import tempfile
from functools import cache
from pathlib import Path

import openpyxl
from openpyxl.styles import Alignment, Font, PatternFill

from autochess_tools import data
from autochess_tools.sim import godot_path

TALENTS = data.REPO / "data" / "talents.json"
WORKBOOK = data.REPO / "docs" / "design" / "talent-workbook.xlsx"
SHEET = "天赋"
GUIDE = "说明"
QUALITY = {1: "银", 2: "金", 3: "彩"}
ROUNDS = {1: 3, 2: 7, 3: 11}
"""第几次天赋在第几回合"""
COLUMNS = {
    "编号": 8,
    "名字": 10,
    "类别": 14,
    "阶段（回合）": 12,
    "品质": 6,
    "单人": 6,
    "多人": 6,
    "说明": 60,
    "草稿编号": 9,
    "效果（写法）": 90,
}
GUIDE_ROWS = [
    (
        "这张表是什么",
        "已实装的天赋，由 just talents 从 data/talents.json 和翻译表生成，不要手改。"
        "草稿和审核意见在桌面的天赋设计表里。",
    ),
    ("编号", "实装的编号（t001…），和草稿编号对照。"),
    ("名字", "还没起，以后每条都起名字（翻译表 talent.<编号>）。"),
    ("类别", "13 类，界面上的图标按它画。"),
    ("阶段（回合）", "能出现在第几回合的天赋：第 3、7、11 回合（第 1、2、3 次）。"),
    ("品质", "银、金、彩。一局三次的品质顺序开局时定下：彩彩银、彩金金各三种顺序，六种里随机一种。"),
    ("单人、多人", "这条在哪种模式里出现。现在只做单人（冒险模式）。"),
    (
        "说明",
        "卡面上的文字（翻译表 talent_desc.<编号>，里面的数是占位符，按这条天赋的效果填好，写法见 data/README.md）。",
    ),
    ("效果（写法）", "游戏实际怎么做，写法见 data/README.md 的 talents.json 一节。when 是什么时候，do 是做什么。"),
    (
        "when",
        "now 拿到时；always 一直生效；round_start 之后每回合开始时；reach_level 等级到了（已经到了就立刻）；"
        "level_up 升级时；refresh 刷新商店时（花钱的和免费的）；buy 买牌时；awaken 合成觉醒时。",
    ),
    (
        "计数和计时",
        "after 选了之后第几个回合起；turns 只在这几个回合；every 每发生几次一次；limit 一共几次；chance 概率。",
    ),
    (
        "do",
        "gold 金币；xp 经验；free_refreshes 免费刷新；modifier 改数；gold_floor 金币的下限（透支）；"
        "block 不能做的操作；card 给牌；pick 从几张里选 1 张；shop 刷一次商店；shop_card 从商店拿一张；"
        "sell_all 全部按原价卖出；deposit 存入；random_talent 随机另一条天赋的效果；next_quality 下一个天赋的品质；"
        "team 全队的加成（按场上的阵容现算，不存在牌上）；tag 给场上的牌打一条标签（存在牌上）；"
        "each 对场上的角色或手牌里的牌各做一次（全场进化、手里的牌每回合变）。"
        "card 写了 tags 时给的牌带着这几条标签（成长装备）。",
    ),
    (
        "全队的加成",
        "tag 给什么（一条加成的标签：strength 战斗力、skills 基础技能（skill 指定一种）加到角色本身；"
        "timing 时机、keyword 词条、awaken 唤醒合并之后最后附加）；"
        "to 给谁（race 种族、bare 没有装备的、awakened 觉醒的、star 星级，"
        "nth 是其中开战时的第几位；不写是场上全体）；"
        "per 按数量算（场上每有 1 名符合的加一份）；need 条件（race 某个种族几名以上、races 几个不同的种族以上、"
        "same_race 都有同一个种族；at_least 写几个数时是几档，tag 里的数按档取）。",
    ),
]
HEAD_FILL = PatternFill("solid", fgColor="D9D9D9")
WRAP = Alignment(wrap_text=True, vertical="top")
type Row = dict[str, str | int]


def talents() -> list[dict]:
    """data/talents.json：一条天赋一项，顺序与文件一致。"""
    with TALENTS.open(encoding="utf-8") as f:
        return json.load(f)


@cache
def descs() -> dict[str, str]:
    """每条天赋填好数的说明：id -> 说明。由 cli/talent_descs.gd 用游戏里的 TalentDB.desc 填。"""
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "descs.json"
        script = "res://cli/talent_descs.gd"
        command = [godot_path(), "--headless", "--path", str(data.REPO), "--script", script, "--", str(out)]
        done = subprocess.run(command, capture_output=True, text=True, check=False)
        # 脚本出错时 Godot 照样以 0 退出，只在标准错误里打印 ERROR 行
        if (
            done.returncode != 0
            or not out.exists()
            or any(line.startswith(("ERROR:", "SCRIPT ERROR:")) for line in done.stderr.splitlines())
        ):
            raise RuntimeError(f"cli/talent_descs.gd 运行失败：\n{done.stderr}")
        return json.loads(out.read_text(encoding="utf-8"))


def talent_row(talent: dict) -> Row:
    """一条天赋在表里的一行。"""
    texts = data.texts()
    tid = talent["id"]
    effects = {"effects": talent["effects"]} | ({"requires": talent["requires"]} if "requires" in talent else {})
    return {
        "编号": tid,
        "名字": texts.get(f"talent.{tid}", ""),
        "类别": texts[f"talent_category.{talent['category']}"],
        "阶段（回合）": "/".join(str(ROUNDS[s]) for s in talent["stages"]),
        "品质": QUALITY[talent["quality"]],
        "单人": "√" if talent["solo"] else "",
        "多人": "√" if talent["multi"] else "",
        "说明": descs()[tid],
        "草稿编号": talent["draft"],
        "效果（写法）": json.dumps(effects, ensure_ascii=False),
    }


def rows() -> list[Row]:
    return [talent_row(t) for t in talents()]


def read(path: Path = WORKBOOK) -> list[Row]:
    """表里"天赋"页的行（按表头读成字典，空格子是 ""）。"""
    sheet = openpyxl.load_workbook(path)[SHEET]
    head = [cell.value for cell in sheet[1]]
    return [
        {name: "" if value is None else value for name, value in zip(head, values, strict=True)}
        for values in sheet.iter_rows(min_row=2, values_only=True)
    ]


def write(path: Path = WORKBOOK) -> None:
    book = openpyxl.Workbook()
    sheet = book.active
    assert sheet is not None
    sheet.title = SHEET
    sheet.append(list(COLUMNS))
    for row in rows():
        sheet.append([row[name] for name in COLUMNS])
    for cell in sheet[1]:
        cell.font = Font(bold=True)
        cell.fill = HEAD_FILL
        sheet.column_dimensions[cell.column_letter].width = COLUMNS[str(cell.value)]
    for line in sheet.iter_rows(min_row=2):
        for cell in line:
            cell.alignment = WRAP
    sheet.freeze_panes = "B2"
    sheet.auto_filter.ref = sheet.dimensions
    guide = book.create_sheet(GUIDE)
    guide.append(["项目", "说明"])
    for item in GUIDE_ROWS:
        guide.append(list(item))
    for cell in guide[1]:
        cell.font = Font(bold=True)
        cell.fill = HEAD_FILL
    guide.column_dimensions["A"].width = 14
    guide.column_dimensions["B"].width = 100
    for line in guide.iter_rows(min_row=2):
        for cell in line:
            cell.alignment = WRAP
    book.save(path)
    print(f"{path}：{sheet.max_row - 1} 条天赋")


if __name__ == "__main__":
    write()
