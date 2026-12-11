"""文档的链接检查（just doc-links）。

查三类：
- Markdown（docs/、各 README、AGENTS.md、PROCESS.md）里的相对链接 [文字](路径#锚点)：
  路径存在，锚点是目标文件里的一个标题；
- Markdown 里反引号括起来的仓库内路径（`docs/design/ui.md`、`scenes/adventure/`、`assets/cards/<id>.png`）存在；
- 代码（.gd、.gdshader、.py、.rs、justfile）里写的 docs/ 路径存在。

指向一份文档的某一节（"xx.md 第 3 节""xx.md 5.11"）时，还查目标文件里有没有这个编号的标题。
存档（docs/takeover/、docs/plans/archive/、带时效的报告）里断的单独列出，不算失败。
"""

from __future__ import annotations

import re
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# 反引号里以这些开头的才当成仓库内的路径（别的如 user:// 的文件名、命令不查）
TOP_DIRS = ("docs", "data", "scripts", "scenes", "tests", "tools", "engine", "cli", "assets", "i18n")
ROOT_FILES = ("AGENTS.md", "PROCESS.md", "README.md", "CLAUDE.md", "justfile", "project.godot", "LICENSE")
CODE_SUFFIXES = (".gd", ".gdshader", ".py", ".rs")
SKIP_DIRS = (".git", ".godot", ".venv", "target", "node_modules", "__pycache__")
ARCHIVE = "docs/plans/archive/"

LINK = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")
CODE_SPAN = re.compile(r"`([^`\n]+)`")
DOC_PATH = re.compile(r"docs/[\w./\-]*[\w/]")
HEADING = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")
SECTION_NO = re.compile(r"^(\d+(?:\.\d+)*)[.\s]")
# 路径后面跟着的节号："第 3 节""第 3、4 节""第 2–5 节""5.11""4.1、4.3"
SECTION_REF = re.compile(r"^[)）]?\s*(?:第\s*(?P<a>\d+(?:\.\d+)*)|(?P<b>\d+\.\d+(?:\.\d+)*))")


@dataclass
class Problem:
    file: Path
    line: int
    target: str
    reason: str

    def archived(self) -> bool:
        return archived(self.file)


def slug(text: str) -> str:
    """GitHub 的标题锚点：小写，去掉标点（中文照留），空格换成连字符。"""
    text = re.sub(r"[^\w\- ]", "", text.strip().lower())
    return text.replace(" ", "-")


_headings: dict[Path, tuple[set[str], set[str]]] = {}


def headings(path: Path) -> tuple[set[str], set[str]]:
    """一份 Markdown 的锚点和标题的编号（"3"、"5.11"）。代码块里的不算。"""
    if path not in _headings:
        anchors: set[str] = set()
        numbers: set[str] = set()
        seen: dict[str, int] = {}
        fenced = False
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.startswith("```"):
                fenced = not fenced
                continue
            m = HEADING.match(line)
            if fenced or not m:
                continue
            title = m.group(2)
            base = slug(title)
            n = seen.get(base, 0)
            seen[base] = n + 1
            anchors.add(base if n == 0 else f"{base}-{n}")
            num = SECTION_NO.match(title)
            if num:
                numbers.add(num.group(1))
        _headings[path] = (anchors, numbers)
    return _headings[path]


def section_problem(target: Path, after: str) -> str | None:
    """路径后面写了节号时，目标里要有这个编号的标题。"""
    if target.suffix != ".md" or not target.is_file():
        return None
    m = SECTION_REF.match(after)
    if not m:
        return None
    number = m.group("a") or m.group("b")
    if number in headings(target)[1]:
        return None
    return f"没有第 {number} 节"


def archived(path: Path) -> bool:
    """存档：接手调查、归档的计划、带时效的报告。"""
    rel = path.relative_to(ROOT).as_posix()
    return rel.startswith(("docs/takeover/", ARCHIVE)) or rel.startswith("docs/design/") and "report" in rel


def moved(dest: Path) -> Path:
    """存档的正文里写的是计划归档之前的路径（docs/plans/<计划>.md），按归档之后的找。"""
    rel = dest.resolve().relative_to(ROOT).as_posix()
    return ROOT / rel.replace("docs/plans/", ARCHIVE, 1) if rel.startswith("docs/plans/") else dest


def in_repo(path: Path) -> bool:
    return path.resolve().is_relative_to(ROOT)


def external(text: str) -> bool:
    """`../design-workspace/` 这类是从仓库根往外数的（仓库外的工作区、资料），不查：
    去掉开头的 ../ 之后的第一段既不是仓库根下的、也不是 docs/ 下的目录或文件。"""
    first = text.lstrip("./").split("/")[0]
    return not ((ROOT / first).exists() or (ROOT / "docs" / first).exists())


def exists(path: Path) -> bool:
    """占位符（<id>、*、{…}）之前的那一段存在就算。"""
    text = path.as_posix()
    cut = min((i for i in (text.find(c) for c in "<*{") if i >= 0), default=-1)
    if cut < 0:
        return path.exists()
    head = text[:cut]
    base = Path(head) if head.endswith("/") else Path(head).parent
    if not base.exists():
        return False
    pattern = text[len(base.as_posix()) + 1 :]
    if "<" in pattern or "{" in pattern:
        return True
    return any(base.glob(pattern))


def check_markdown(path: Path) -> list[Problem]:
    problems: list[Problem] = []
    fenced = False
    for no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.startswith("```"):
            fenced = not fenced
            continue
        if fenced:
            continue
        for m in LINK.finditer(line):
            problems += check_link(path, no, m.group(1), line[m.end() :])
        for m in CODE_SPAN.finditer(line):
            problems += check_span(path, no, m.group(1), line[m.end() :])
    return problems


def check_link(path: Path, no: int, target: str, after: str) -> list[Problem]:
    if re.match(r"^[a-z]+:", target) or target.startswith("#") and not target[1:]:
        return []
    file_part, _, anchor = target.partition("#")
    dest = path if not file_part else (path.parent / file_part)
    if file_part and not in_repo(dest):
        return []
    if not dest.exists():
        return [Problem(path, no, target, "不存在")]
    if anchor and dest.suffix == ".md" and anchor not in headings(dest)[0]:
        return [Problem(path, no, target, "没有这个锚点")]
    reason = section_problem(dest, after)
    return [Problem(path, no, target, reason)] if reason else []


def check_span(path: Path, no: int, text: str, after: str) -> list[Problem]:
    text = re.sub(r":\d+(-\d+)?$", "", text.strip().removeprefix("res://"))
    if " " in text or "：" in text or text.startswith(("user://", "http")):
        return []
    if text.startswith(("../", "./")):
        dest = path.parent / text
        if not in_repo(dest) or external(text):
            return []
    elif text.split("/")[0] in TOP_DIRS and "/" in text or text in ROOT_FILES:
        # 各目录的 README 里也有相对自己目录写的（tests/README.md 的 `tools/capture.gd`）
        local = path.parent / text
        dest = local if path.parent != ROOT and exists(local) else ROOT / text
    elif text.endswith(".md") and "/" not in text:
        # 只写了文件名的文档：同一个目录、仓库根下、活文档里有就算（目录列表里的简写）；
        # 只在归档的计划里有的，多半是没改的旧路径
        if (path.parent / text).exists() or (ROOT / text).exists():
            dest = path.parent / text if (path.parent / text).exists() else ROOT / text
        else:
            found = [q.relative_to(ROOT).as_posix() for q in ROOT.glob(f"docs/**/{text}")]
            if not found or any(not f.startswith(ARCHIVE) for f in found):
                return []
            return [Problem(path, no, text, f"只在归档里（{found[0]}）")]
    else:
        return []
    if not exists(dest) and not (archived(path) and exists(moved(dest))):
        return [Problem(path, no, text, "不存在")]
    reason = section_problem(dest, after)
    return [Problem(path, no, text, reason)] if reason else []


def check_code(path: Path) -> list[Problem]:
    problems: list[Problem] = []
    for no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        for m in DOC_PATH.finditer(line):
            dest = ROOT / m.group(0)
            if not exists(dest):
                problems.append(Problem(path, no, m.group(0), "不存在"))
                continue
            reason = section_problem(dest, line[m.end() :])
            if reason:
                problems.append(Problem(path, no, m.group(0), reason))
    return problems


def files() -> tuple[list[Path], list[Path]]:
    def walk(pattern: str) -> list[Path]:
        return [p for p in ROOT.glob(pattern) if not any(part in SKIP_DIRS for part in p.relative_to(ROOT).parts)]

    docs = sorted({*walk("docs/**/*.md"), *walk("**/README.md"), ROOT / "AGENTS.md", ROOT / "PROCESS.md"})
    code = sorted({p for suffix in CODE_SUFFIXES for p in walk(f"**/*{suffix}")} | {ROOT / "justfile"})
    return docs, code


def main() -> int:
    docs, code = files()
    problems = [p for f in docs for p in check_markdown(f)] + [p for f in code for p in check_code(f)]
    live = [p for p in problems if not p.archived()]
    archived = [p for p in problems if p.archived()]
    for title, group in (("活文档和代码", live), ("存档（不修）", archived)):
        print(f"{title}：{len(group)} 处")
        for p in group:
            print(f"  {p.file.relative_to(ROOT)}:{p.line}  {p.target}  {p.reason}")
    print(f"查了 {len(docs)} 份文档、{len(code)} 个代码文件")
    return 1 if live else 0


if __name__ == "__main__":
    sys.exit(main())
