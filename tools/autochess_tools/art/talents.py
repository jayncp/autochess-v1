"""天赋的素材（docs/plans/adventure-mvp-ui.md 4.4，照样稿 design-workspace/mockups/adventure/adventure.js 的 catIcon、
talentCardHTML、talentBackHTML 和 adventure.css 的 .tcard 画），写到 assets/ui/talents/：

- <类别>_<品质>.png：天赋的图标，八角徽章（外圈是品质的材质：1 银、2 金、3 彩，里面一个类别的图形），13 个类别 × 3 种品质。
  八角占 64 网格，四周各留 PAD 给阴影和光晕（TalentBadge 按这个比例放大画）；
- card_<品质>.png：天赋卡的正面（品质材质的边框、深色的底、上面一团光），说明和图标在游戏里画；
- back_<品质>.png：背面（同一品质的框、菱格纹、八角的封印，问号在游戏里写）。
  卡是竖的，414×460（宽是高的 0.9，TalentCard.ASPECT；选天赋的弹窗里高约屏幕的一半），游戏里按九宫格拉伸（TalentCard.MARGIN）。

用法：just art
"""

from autochess_tools.art.render import svg_to_png
from autochess_tools.data import REPO

OCT = "M19 2h26l17 17v26L45 62H19L2 45V19z"
OCT_IN = "M21.5 8h21L56 21.5v21L42.5 56h-21L8 42.5v-21z"
PAD = 8  # 徽章四周留的空（64 网格）

# 品质的材质：外圈的渐变（彩色是斜的）、里面的底、图形的填充和深色细部、光晕
QUALITY = {
    1: {
        "rim": '<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff"/>'
        '<stop offset=".45" stop-color="#c3ccd8"/><stop offset="1" stop-color="#5f6a7a"/></linearGradient>',
        "inner": ("#3e4c66", "#0d121e"),
        "glyph": ("#eef4ff", "#46536e"),
        "glow": "",
        "bg": ("#3d4b66", "#151b2a", "#0a0d16"),
        "light": "rgba(200,220,255,.3)",
    },
    2: {
        "rim": '<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff3c0"/>'
        '<stop offset=".45" stop-color="#f0b93a"/><stop offset="1" stop-color="#7a4c08"/></linearGradient>',
        "inner": ("#5a3c0c", "#150c02"),
        "glyph": ("#fff3d0", "#8a5a10"),
        "glow": "rgba(255,200,90,.45)",
        "bg": ("#5c3f10", "#1e1405", "#0e0902"),
        "light": "rgba(255,210,110,.35)",
    },
    3: {
        "rim": '<linearGradient id="rim" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ff7ad0"/>'
        '<stop offset=".28" stop-color="#ffc94a"/><stop offset=".52" stop-color="#4fe0a8"/><stop offset=".76" stop-color="#4a9cff"/>'
        '<stop offset="1" stop-color="#a86bff"/></linearGradient>',
        "inner": ("#4a2a78", "#0e0620"),
        "glyph": ("#ffffff", "#6a3aa0"),
        "glow": "rgba(210,150,255,.6)",
        "bg": ("#4a2a78", "#1a0f30", "#0c0618"),
        "light": "rgba(210,150,255,.42)",
    },
}

# 13 个类别的图形（48 网格，浅色填充、深色描边；DK 是深色的细部），类别的 id 同 TalentDB.CATEGORIES
DK = 'class="dk"'
GLYPHS = {
    "resource": '<circle cx="21" cy="27" r="16"/><path class="dk" d="M21 17.5 27.5 27 21 36.5 14.5 27z"/>'
    '<path d="M38 3h5v7h7v5h-7v7h-5v-7h-7v-5h7z"/>',
    "income": '<path d="M24 5A19 19 0 0 1 42.6 27.95L46.5 28.8 35.7 35.7 33.8 26.1 37.69 26.91A14 14 0 0 0 24 10z"/>'
    '<path d="M24 43A19 19 0 0 1 5.4 20.05L1.5 19.2 12.3 12.3 14.2 21.9 10.31 21.09A14 14 0 0 0 24 38z"/>'
    '<circle cx="24" cy="24" r="9.5"/><path class="dk" d="M24 18.5 28 24l-4 5.5-4-5.5z"/>',
    "interest": '<circle cx="16" cy="31" r="10.5"/><circle cx="27" cy="25" r="10.5"/>'
    '<path class="dk" d="M27 19.5 31 25l-4 5.5-4-5.5z"/><path d="M39 4l8 9h-5v9h-6v-9h-5z"/>',
    "life": '<path d="M24 43 7.5 26.5A10.5 10.5 0 0 1 24 13.6 10.5 10.5 0 0 1 40.5 26.5z"/>',
    "level": '<path d="M24 2 46 24 24 46 2 24z"/><path class="dk" d="M24 12l10 11h-6v11h-8V23h-6z"/>',
    "shop": '<path d="M8 17h32l3 27H5z"/><path d="M15 19v-5a9 9 0 0 1 18 0v5h-4.5v-5a4.5 4.5 0 0 0-9 0v5z"/>'
    '<path class="dk" d="M24 24.5 28.5 30.5 24 36.5 19.5 30.5z"/>',
    "character": '<rect x="9" y="3" width="30" height="42" rx="3.5"/><circle class="dk" cx="24" cy="19" r="5.5"/>'
    '<path class="dk" d="M13.5 39c0-7.5 4.5-12 10.5-12s10.5 4.5 10.5 12z"/>',
    "equipment": '<rect x="9" y="3" width="30" height="42" rx="3.5"/>'
    '<path class="dk" d="M31 9l3 3-12.5 14.5-3-3zM14.5 25l2-2 8.5 8.5-2 2zM15 33l2.5 2.5-4 4-2.5-2.5z"/>',
    "awaken": '<rect x="7" y="7" width="23" height="32" rx="3" transform="rotate(-9 18 23)"/>'
    '<path d="M35 17l3 9 9 3-9 3-3 9-3-9-9-3 9-3z"/>',
    "item": '<path d="M18.5 3h11v5h-2v8.5l11 17.5a6 6 0 0 1-5.1 9.2H14.6A6 6 0 0 1 9.5 34L20.5 16.5V8h-2z"/>'
    '<path class="dk" d="M14.8 31h18.4l3.3 5.3a3.2 3.2 0 0 1-2.7 4.9H14.2a3.2 3.2 0 0 1-2.7-4.9z"/>',
    "power": '<path d="M24 4l15 12h-9l-6-5-6 5H9z"/><path d="M24 17l15 12h-9l-6-5-6 5H9z"/>'
    '<path d="M24 30l15 12h-9l-6-5-6 5H9z"/>',
    "race": '<circle cx="9.5" cy="17" r="5"/><path d="M1 40c0-7 3.5-11.5 8.5-11.5s8.5 4.5 8.5 11.5z"/>'
    '<circle cx="38.5" cy="17" r="5"/><path d="M30 40c0-7 3.5-11.5 8.5-11.5S47 33 47 40z"/>'
    '<circle cx="24" cy="13" r="6.5"/><path d="M11.5 44c0-9.5 5.5-15 12.5-15s12.5 5.5 12.5 15z"/>',
    "gamble": '<rect x="7" y="7" width="34" height="34" rx="7" transform="rotate(12 24 24)"/>'
    '<g class="dk" transform="rotate(12 24 24)"><circle cx="15" cy="15" r="3.4"/><circle cx="24" cy="24" r="3.4"/>'
    '<circle cx="33" cy="33" r="3.4"/></g>',
}


def badge(category: str, quality: int) -> str:
    """一个类别、一种品质的徽章：外圈品质的材质（黑边），里面深色的底，中间类别的图形（金、彩的带一圈光晕）"""
    q = QUALITY[quality]
    inner = (
        f'<radialGradient id="in" cx=".5" cy=".38" r=".7"><stop offset="0" stop-color="{q["inner"][0]}"/>'
        f'<stop offset="1" stop-color="{q["inner"][1]}"/></radialGradient>'
    )
    glow = f'<feDropShadow dx="0" dy="0" stdDeviation="2.5" flood-color="{q["glow"]}"/>' if q["glow"] else ""
    shadow = f'<filter id="shadow" x="-30%" y="-30%" width="160%" height="160%">{glow}<feDropShadow dx="0" dy="2" stdDeviation="1.8" flood-color="rgba(0,0,0,.6)"/></filter>'
    light, dark = q["glyph"]
    glyph = GLYPHS[category].replace(DK, f'fill="{dark}" stroke="none"')
    body = (
        f'<g filter="url(#shadow)"><path d="{OCT}" fill="url(#rim)" stroke="#000" stroke-width="2"/></g>'
        f'<path d="{OCT_IN}" fill="url(#in)" stroke="rgba(0,0,0,.7)" stroke-width="1.2"/>'
        f'<g transform="translate(14 14) scale(.75)" fill="{light}" stroke="#140a00" stroke-width="2.6" stroke-linejoin="round"'
        f' paint-order="stroke">{glyph}</g>'
    )
    size = 64 + 2 * PAD
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-PAD} {-PAD} {size} {size}" width="{size}" height="{size}">'
        f"<defs>{q['rim']}{inner}{shadow}</defs>{body}</svg>"
    )


# ---------- 天赋卡（样稿 .tcard：边框 5、圆角 16，里面一圈 3 的暗边；上面一团光） ----------

W, H = 414, 460
BORDER, RADIUS = 5, 16


def _frame(quality: int, inside: str, light: bool) -> str:
    q = QUALITY[quality]
    bg = q["bg"]
    defs = (
        f"{q['rim']}"
        f'<radialGradient id="bg" cx=".5" cy=".18" r="1" gradientTransform="translate(.5 .18) scale(1.1 .7) translate(-.5 -.18)">'
        f'<stop offset="0" stop-color="{bg[0]}"/><stop offset=".62" stop-color="{bg[1]}"/><stop offset="1" stop-color="{bg[2]}"/>'
        "</radialGradient>"
        f'<radialGradient id="light" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="{q["light"]}"/>'
        f'<stop offset=".88" stop-color="{q["light"]}" stop-opacity="0"/></radialGradient>'
        f'<clipPath id="clip"><rect x="{BORDER}" y="{BORDER}" width="{W - 2 * BORDER}" height="{H - 2 * BORDER}"'
        f' rx="{RADIUS - BORDER}"/></clipPath>'
    )
    glow_r = (W - 2 * BORDER) * 0.4
    body = (
        f'<rect width="{W}" height="{H}" rx="{RADIUS}" fill="url(#rim)"/>'
        f'<g clip-path="url(#clip)"><rect x="{BORDER}" y="{BORDER}" width="{W - 2 * BORDER}" height="{H - 2 * BORDER}" fill="url(#bg)"/>'
        + (f'<circle cx="{W / 2}" cy="{BORDER + H * 0.02 + glow_r}" r="{glow_r}" fill="url(#light)"/>' if light else "")
        + inside
        + f'<rect x="{BORDER}" y="{BORDER}" width="{W - 2 * BORDER}" height="{H - 2 * BORDER}" rx="{RADIUS - BORDER}" fill="none"'
        ' stroke="rgba(0,0,0,.55)" stroke-width="6"/></g>'
    )
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}"><defs>{defs}</defs>{body}</svg>'


def card(quality: int) -> str:
    return _frame(quality, "", True)


def back(quality: int) -> str:
    """背面：菱格纹（两组斜线，间距 24）和中间八角的封印（120 见方）"""
    lines = ""
    for x in range(-H, W + H, 24):
        lines += f"M{x} 0l{H} {H}M{x} {H}l{H} {-H}"
    k = 120 / 64
    seal = (
        f'<g transform="translate({W / 2 - 60} {H / 2 - 60}) scale({k})">'
        f'<path d="{OCT}" fill="rgba(0,0,0,.45)" stroke="rgba(255,240,200,.55)" stroke-width="{2.5 / k}"/>'
        f'<path d="{OCT_IN}" fill="none" stroke="rgba(255,240,200,.25)" stroke-width="{1.5 / k}"/></g>'
    )
    inside = f'<path d="{lines}" stroke="rgba(255,255,255,.036)" stroke-width="2"/>' + seal
    return _frame(quality, inside, False)


def main() -> None:
    out = REPO / "assets" / "ui" / "talents"
    for category in GLYPHS:
        for quality in QUALITY:
            svg_to_png(badge(category, quality), out / f"{category}_{quality}.png", zoom=2)
    for quality in QUALITY:
        svg_to_png(card(quality), out / f"card_{quality}.png")
        svg_to_png(back(quality), out / f"back_{quality}.png")
    print(f"天赋：{len(GLYPHS) * len(QUALITY)} 个图标、{len(QUALITY)} 种品质的正面和背面")


if __name__ == "__main__":
    main()
