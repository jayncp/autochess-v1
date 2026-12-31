"""冒险模式的素材（docs/design/art-direction.md 3.8，照样稿 design-workspace/scripts/gen_adventure_icons.py 和 adventure.css 画）：

- assets/ui/adventure/：生命（满 life_full、空 life_empty、上限被扣掉 life_sealed），回合进度的标记（普通、天赋、事件、多人的拍卖、最终对手、
  精英，打过的回合：赢、平、输），钻石（局外货币 diamond）。彩色的，直接用；
- assets/ui/card/item_back.png、item_front.png：效果牌的卡面（300×420，和角色卡同大，四周各留 MARGIN）：
  back 是青紫的底和放射的光纹（画在卡图下面），front 是法术材质的外框、名字的横幅、羊皮纸的说明框、左上角的星光记号（画在卡图上面）；
- assets/ui/items/<id>.png：不是卡包的效果牌的卡图（快速升级、初级快速升级、对着一张牌用的）：发光的圆里一个图形。卡包的卡图是仓库外画的，
  在 assets/items/；
- assets/ui/events/<id>.png：特殊事件的图标（docs/design/ui.md 6.9），同样是发光的圆里一个图形：青色是普通的事件，
  魔鬼交易、精英是红的（主动选的风险）。以后再换成画的。

用法：just art
"""

from autochess_tools.art.icons import ICONS
from autochess_tools.art.render import svg_to_png
from autochess_tools.data import REPO

HEART = (
    "M32 57C18 47 5 37 5 22.5 5 13.5 12 6.5 20.5 6.5c5.2 0 9.2 2.8 11.5 7 2.3-4.2 6.3-7 11.5-7"
    "C52 6.5 59 13.5 59 22.5 59 37 46 47 32 57z"
)
# 宝石的刻面：从心的中间往外的几条线
FACETS = "M32 20 20.5 6.5M32 20 43.5 6.5M32 20 5.5 24M32 20 58.5 24M32 20 32 57M32 20 14 42M32 20 50 42"
DIAMOND = "M32 12 50 32 32 52 14 32z"
PRISM = (
    '<stop offset="0" stop-color="#ff9ad8"/><stop offset=".3" stop-color="#ffd56e"/><stop offset=".55" stop-color="#8af5c6"/>'
    '<stop offset=".8" stop-color="#7ab8ff"/><stop offset="1" stop-color="#c58aff"/>'
)
SPARKLE = "M32 13 35.6 27.2 50 31 35.6 34.8 32 49 28.4 34.8 14 31 28.4 27.2z"
COMPASS = (
    '<circle cx="32" cy="32" r="15" fill="none" stroke="#9ff0e4" stroke-width="2" opacity=".7"/>'
    '<path d="M32 14 36 32 32 50 28 32z" fill="#e8fffb" stroke="#05070f" stroke-width="1.2"/>'
    '<path d="M32 14 36 32H28z" fill="#ff7a62"/>'
    '<path d="M14 32 32 28.5 50 32 32 35.5z" fill="#7fd8cc" stroke="#05070f" stroke-width="1.2" opacity=".9"/>'
    '<circle cx="32" cy="32" r="3" fill="#05070f"/>'
)
GAVEL = (
    '<rect x="12" y="45" width="24" height="6.5" rx="2" fill="#c98a3a" stroke="#05070f" stroke-width="1.6"/>'
    '<g transform="translate(28 26) rotate(-38)">'
    '<rect x="-3.2" y="4" width="6.4" height="30" rx="3" fill="#c98a3a" stroke="#05070f" stroke-width="1.6"/>'
    '<rect x="-15" y="-8" width="30" height="16" rx="3" fill="#ffd98a" stroke="#05070f" stroke-width="1.6"/>'
    '<rect x="-15" y="-8" width="6" height="16" rx="2" fill="#fff3cf" stroke="#05070f" stroke-width="1.2"/>'
    '<rect x="9" y="-8" width="6" height="16" rx="2" fill="#fff3cf" stroke="#05070f" stroke-width="1.2"/></g>'
)
CROWN = (
    '<path d="M17 41 14 22l9.5 8L32 16l8.5 14 9.5-8-3 19z" fill="#ffd257" stroke="#3a1600" stroke-width="2"'
    ' stroke-linejoin="round"/>'
    '<rect x="17" y="41" width="30" height="6" rx="1.5" fill="#e0a72a" stroke="#3a1600" stroke-width="2"/>'
    '<circle cx="32" cy="31" r="3" fill="#e5483b" stroke="#3a1600" stroke-width="1.2"/>'
    '<circle cx="14" cy="21" r="2.6" fill="#ffe9a8" stroke="#3a1600" stroke-width="1.2"/>'
    '<circle cx="32" cy="15" r="2.6" fill="#ffe9a8" stroke="#3a1600" stroke-width="1.2"/>'
    '<circle cx="50" cy="21" r="2.6" fill="#ffe9a8" stroke="#3a1600" stroke-width="1.2"/>'
)
HELM = (
    '<path d="M20 44V30c0-8 5.5-13 12-13s12 5 12 13v14l-6-3v-7h-12v7z" fill="#d8dde6" stroke="#05070f"'
    ' stroke-width="2" stroke-linejoin="round"/>'
    '<path d="M20 29c-6-1-9-6-9-12 3 3 6 4.5 9.5 5M44 29c6-1 9-6 9-12-3 3-6 4.5-9.5 5" fill="#f4ead2"'
    ' stroke="#05070f" stroke-width="2" stroke-linejoin="round"/>'
    '<path d="M26 34h12" stroke="#05070f" stroke-width="2.5"/><path d="M32 18v13" stroke="#05070f" stroke-width="2" opacity=".5"/>'
)


def svg64(body: str, defs: str = "") -> str:
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs>{defs}</defs>{body}</svg>'


def heart(
    fill_stops: str, rim: tuple[str, str], name: str, extra: str = "", facets: float = 0.22, shine: bool = True
) -> str:
    """一颗宝石的心：投影、黑边、径向渐变的填充、刻面、高光、金属的外圈"""
    defs = (
        f'<radialGradient id="{name}f" cx=".38" cy=".3" r=".8">{fill_stops}</radialGradient>'
        f'<linearGradient id="{name}r" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{rim[0]}"/>'
        f'<stop offset="1" stop-color="{rim[1]}"/></linearGradient>'
        f'<clipPath id="{name}c"><path d="{HEART}"/></clipPath>'
    )
    body = (
        f'<path d="{HEART}" transform="translate(0 2.5)" fill="#000" opacity=".45"/>'
        f'<path d="{HEART}" fill="none" stroke="#120804" stroke-width="7" stroke-linejoin="round"/>'
        f'<path d="{HEART}" fill="url(#{name}f)"/>'
        f'<g clip-path="url(#{name}c)"><path d="{FACETS}" stroke="#fff" stroke-opacity="{facets}" stroke-width="1.2"'
        f' fill="none"/>{extra}</g>'
    )
    if shine:
        body += (
            '<path d="M13 17c1.5-5 7-7.5 11-5.5-4.5 1-8 3.8-9.5 8.5z" fill="#fff" opacity=".75"/>'
            '<circle cx="45" cy="15" r="2.2" fill="#fff" opacity=".55"/>'
        )
    body += f'<path d="{HEART}" fill="none" stroke="url(#{name}r)" stroke-width="3.2" stroke-linejoin="round"/>'
    return svg64(body, defs)


GEM = "M20 12H44L56 25 32 56 8 25z"
# 钻石的刻面：左冠、台面、右冠，下面左右两块（中间那块是底色）；左上亮、右下暗
GEM_FACETS = (
    ("M20 12 8 25H24z", "#fff", 0.45),
    ("M20 12H44L40 25H24z", "#fff", 0.22),
    ("M44 12 56 25H40z", "#000", 0.08),
    ("M8 25H24L32 56z", "#fff", 0.14),
    ("M40 25H56L32 56z", "#000", 0.3),
)
GEM_LINES = "M8 25H56M24 25 20 12M40 25 44 12M24 25 32 56M40 25 32 56"
GLINT = "M22 12.5 23.1 15.9 26.5 17 23.1 18.1 22 21.5 20.9 18.1 17.5 17 20.9 15.9z"


def gem(name: str) -> str:
    """钻石（局外货币）：蓝色的宝石，同宝石的心的画法：投影、黑边、渐变的填充、刻面、亮的外圈，左上一点闪光"""
    defs = (
        f'<linearGradient id="{name}f" x1="0" y1="0" x2=".6" y2="1"><stop offset="0" stop-color="#c8f2ff"/>'
        '<stop offset=".45" stop-color="#3fa9f5"/><stop offset="1" stop-color="#123a9c"/></linearGradient>'
        f'<linearGradient id="{name}r" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f2fbff"/>'
        '<stop offset="1" stop-color="#6f9fd8"/></linearGradient>'
    )
    facets = "".join(f'<path d="{d}" fill="{color}" opacity="{alpha}"/>' for d, color, alpha in GEM_FACETS)
    body = (
        f'<path d="{GEM}" transform="translate(0 2.5)" fill="#000" opacity=".45"/>'
        f'<path d="{GEM}" fill="none" stroke="#04081a" stroke-width="7" stroke-linejoin="round"/>'
        f'<path d="{GEM}" fill="url(#{name}f)"/>{facets}'
        f'<path d="{GEM_LINES}" stroke="#fff" stroke-opacity=".45" stroke-width="1.2" fill="none"/>'
        f'<path d="{GEM}" fill="none" stroke="url(#{name}r)" stroke-width="2.6" stroke-linejoin="round"/>'
        f'<path d="{GLINT}" fill="#fff"/>'
    )
    return svg64(body, defs)


def node(ring: str, fill: str, inner: str, name: str, ring_stops: str = "") -> str:
    """回合进度上的一个圆形节点：深色底、彩色的圈（ring_stops 给的是渐变），里面是图形"""
    defs = (
        f'<radialGradient id="{name}g" cx=".4" cy=".3" r=".8"><stop offset="0" stop-color="{fill}"/>'
        '<stop offset="1" stop-color="#05070f"/></radialGradient>'
    )
    if ring_stops:
        defs += f'<linearGradient id="{name}r" x1="0" y1="0" x2="1" y2="1">{ring_stops}</linearGradient>'
    stroke = f"url(#{name}r)" if ring_stops else ring
    body = (
        '<circle cx="32" cy="34" r="27" fill="#000" opacity=".45"/>'
        '<circle cx="32" cy="32" r="27" fill="none" stroke="#05070f" stroke-width="7"/>'
        f'<circle cx="32" cy="32" r="27" fill="url(#{name}g)"/>'
        f'<circle cx="32" cy="32" r="27" fill="none" stroke="{stroke}" stroke-width="3.5"/>{inner}'
    )
    return svg64(body, defs)


def diamond(fill: str, inner: str, ring: str = "", width: float = 5) -> str:
    """打过的回合和普通回合：一枚菱形"""
    body = f'<path d="{DIAMOND}" fill="#000" opacity=".45" transform="translate(0 2)"/>'
    body += f'<path d="{DIAMOND}" fill="{fill}" stroke="#05070f" stroke-width="{width}" stroke-linejoin="round"/>'
    if ring:
        body += f'<path d="{DIAMOND}" fill="{fill}" stroke="{ring}" stroke-width="2.6" stroke-linejoin="round"/>'
    return svg64(body + inner)


ICONS64 = {
    # 生命：红宝石的心（满）、空的心座（空）、上限被扣掉的（灰石头、裂开，魔鬼交易的紫色裂口）
    "life_full": heart(
        '<stop offset="0" stop-color="#ff9a9a"/><stop offset=".45" stop-color="#e2263a"/><stop offset="1" stop-color="#5e0614"/>',
        ("#fff0b8", "#c08a2a"),
        "lf",
    ),
    "life_empty": heart(
        '<stop offset="0" stop-color="#2a1a26"/><stop offset="1" stop-color="#0b0710"/>',
        ("#a98a55", "#5e4520"),
        "le",
        facets=0.06,
        shine=False,
    ),
    "life_sealed": heart(
        '<stop offset="0" stop-color="#3b3542"/><stop offset="1" stop-color="#15121a"/>',
        ("#77707f", "#3c3644"),
        "ls",
        extra='<path d="M33 13 28 24l7 6-6 9 5 7-3 9" fill="none" stroke="#05030a" stroke-width="4.5" stroke-linejoin="round"/>'
        '<path d="M33 13 28 24l7 6-6 9 5 7-3 9" fill="none" stroke="#b26bff" stroke-width="1.8" stroke-linejoin="round"/>',
        facets=0.05,
        shine=False,
    ),
    # 回合进度：普通回合是一枚菱形；天赋（棱彩的圈、星芒）、事件（青色的圈、罗盘）、最终对手（红底金冠）、精英（红圈、角盔，以后用）
    "round_normal": diamond("#1a2148", "", ring="#ffd98a", width=6),
    "round_talent": node(
        "",
        "#3a2a66",
        f'<path d="{SPARKLE}" fill="#fff6e0" stroke="#05070f" stroke-width="1.6" stroke-linejoin="round"/>'
        '<circle cx="45" cy="18" r="2.4" fill="#fff6e0"/><circle cx="19" cy="45" r="1.8" fill="#fff6e0"/>',
        "rt",
        ring_stops=PRISM,
    ),
    "round_event": node("#4fd1c5", "#0f4a4a", COMPASS, "re"),
    "round_auction": node("#c79bff", "#3d2470", GAVEL, "ra"),  # 多人的拍卖（紫色的圈、拍卖槌）
    "round_final": node("#ff6a55", "#7a1020", CROWN, "rf"),
    "round_elite": node("#ff6a55", "#5a0c18", HELM, "rl"),
    # 打过的回合：赢（金色对号）、平（灰色的等号）、输（红色的叉）
    "round_win": diamond(
        "#e0a72a",
        '<path d="m24 32 6 6 11-12" fill="none" stroke="#2a1800" stroke-width="4.5" stroke-linecap="round"'
        ' stroke-linejoin="round"/>',
    ),
    "round_draw": diamond(
        "#8a909e", '<path d="M25 28.5h14M25 35.5h14" stroke="#1a1d26" stroke-width="4" stroke-linecap="round"/>'
    ),
    "round_loss": diamond(
        "#b8283a", '<path d="m26 26 12 12m0-12L26 38" stroke="#fff0e8" stroke-width="4" stroke-linecap="round"/>'
    ),
    # 王冠（通关、止步的结算页、战斗结束时最后一个回合的结果上面）：金的、灰的
    "crown": svg64(CROWN),
    "crown_gray": svg64(
        f'<g filter="url(#gray)">{CROWN}</g>', '<filter id="gray"><feColorMatrix type="saturate" values="0"/></filter>'
    ),
    # 钻石（局外货币）：结算页，以后图鉴的顶栏、买皮肤
    "diamond": gem("dm"),
}

# ---------- 效果牌的卡面（样稿 adventure.css 的 .card.effect，坐标按 300×420 的卡，边框 7） ----------

W, H, R = 300, 420, 18
MARGIN = 32  # 和角色卡的边框图一样四周留空（cards 的 ornaments.MARGIN）
ZOOM = 2
BANNER = (7, 253, 286, 54)  # 名字的横幅
SCROLL = (19, 317, 262, 84)  # 说明的羊皮纸框


def card_svg(body: str, defs: str) -> str:
    view = f"{-MARGIN} {-MARGIN} {W + 2 * MARGIN} {H + 2 * MARGIN}"
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}"><defs>{defs}</defs>{body}</svg>'


def item_back() -> str:
    """底：青紫的径向渐变，卡图后面一圈放射的光纹（越往外越淡）"""
    cx, cy = 150, 0.34 * H
    # 每 18 度一道 6 度宽的光
    wedge = f"M{cx} {cy}L{cx} {cy - 420}L{cx + 420 * 0.1045:.1f} {cy - 420 * 0.9945:.1f}Z"
    rays = [f'<path transform="rotate({i * 18} {cx} {cy})" d="{wedge}"/>' for i in range(20)]
    defs = (
        f'<radialGradient id="bg" cx=".5" cy=".34" r=".72" gradientTransform="translate(.5 .34) scale(1 .7) translate(-.5 -.34)">'
        '<stop offset="0" stop-color="#3e2c86"/><stop offset=".62" stop-color="#170f3c"/><stop offset="1" stop-color="#0a0820"/>'
        "</radialGradient>"
        f'<radialGradient id="fade" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{0.62 * 300}">'
        '<stop offset=".32" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>'
        '<mask id="m"><rect x="0" y="0" width="300" height="420" fill="url(#fade)"/></mask>'
        f'<clipPath id="clip"><rect x="0" y="0" width="{W}" height="{H}" rx="{R}"/></clipPath>'
    )
    body = (
        f'<rect x="0" y="0" width="{W}" height="{H}" rx="{R}" fill="url(#bg)"/>'
        f'<g clip-path="url(#clip)" mask="url(#m)" fill="#96e6ff" fill-opacity=".09">{"".join(rays)}</g>'
    )
    return card_svg(body, defs)


def item_front() -> str:
    """上面：外框（青、蓝、紫的渐变，里面一圈黑线和一圈淡青线）、名字的横幅、羊皮纸、左上角的星光记号"""
    bx, by, bw, bh = BANNER
    sx, sy, sw, sh = SCROLL
    defs = (
        '<linearGradient id="rim" x1="0" y1="0" x2=".55" y2="1"><stop offset="0" stop-color="#b6fff2"/>'
        '<stop offset=".22" stop-color="#5fd6e6"/><stop offset=".52" stop-color="#6a7bff"/>'
        '<stop offset=".78" stop-color="#c27cff"/><stop offset="1" stop-color="#8af2ff"/></linearGradient>'
        '<linearGradient id="banner" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#4d3cae"/>'
        '<stop offset="1" stop-color="#22186a"/></linearGradient>'
        '<linearGradient id="paper" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f6ecd0"/>'
        '<stop offset="1" stop-color="#dcc79a"/></linearGradient>'
        '<radialGradient id="burn" cx=".5" cy=".5" r=".75"><stop offset=".6" stop-color="#78501a" stop-opacity="0"/>'
        '<stop offset="1" stop-color="#78501a" stop-opacity=".35"/></radialGradient>'
        '<linearGradient id="mark" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#c4fff6"/>'
        '<stop offset="1" stop-color="#6a7bff"/></linearGradient>'
        '<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter>'
        '<filter id="shadow" x="-20%" y="-50%" width="140%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>'
    )
    spark = ICONS["spark"]
    mx, my, ms = 19 + 19, 19 + 19, 38  # 记号的中心、边长
    body = (
        # 名字的横幅：下面一道投影，上下两条亮青的线
        f'<rect x="{bx}" y="{by + 4}" width="{bw}" height="{bh}" fill="#000" opacity=".5" filter="url(#shadow)"/>'
        f'<rect x="{bx}" y="{by}" width="{bw}" height="{bh}" fill="url(#banner)"/>'
        f'<rect x="{bx}" y="{by}" width="{bw}" height="2" fill="#a8f0ff"/>'
        f'<rect x="{bx}" y="{by + bh - 2}" width="{bw}" height="2" fill="#a8f0ff"/>'
        # 羊皮纸
        f'<rect x="{sx}" y="{sy}" width="{sw}" height="{sh}" rx="8" fill="url(#paper)"/>'
        f'<rect x="{sx}" y="{sy}" width="{sw}" height="{sh}" rx="8" fill="url(#burn)"/>'
        f'<rect x="{sx + 0.75}" y="{sy + 0.75}" width="{sw - 1.5}" height="{sh - 1.5}" rx="7.5" fill="none" stroke="#8a6a30"'
        ' stroke-width="1.5"/>'
        # 外框：发光、渐变的宽边、里面的黑线和淡青线
        f'<rect x="3.5" y="3.5" width="{W - 7}" height="{H - 7}" rx="{R - 3}" fill="none" stroke="#8af2ff" stroke-width="6"'
        ' stroke-opacity=".45" filter="url(#glow)"/>'
        f'<rect x="3.5" y="3.5" width="{W - 7}" height="{H - 7}" rx="{R - 3}" fill="none" stroke="url(#rim)" stroke-width="7"/>'
        f'<rect x="8" y="8" width="{W - 16}" height="{H - 16}" rx="{R - 7}" fill="none" stroke="#000" stroke-opacity=".6"'
        ' stroke-width="2"/>'
        f'<rect x="10" y="10" width="{W - 20}" height="{H - 20}" rx="{R - 9}" fill="none" stroke="#a0f0ff"'
        ' stroke-opacity=".22" stroke-width="2"/>'
        f'<rect x="0.5" y="0.5" width="{W - 1}" height="{H - 1}" rx="{R}" fill="none" stroke="#000" stroke-opacity=".7"/>'
        # 左上角的星光记号：转 45 度的方块，里面一颗星芒
        f'<g transform="rotate(45 {mx} {my})">'
        f'<rect x="{mx - ms / 2}" y="{my - ms / 2}" width="{ms}" height="{ms}" rx="6" fill="#8af2ff" opacity=".7"'
        ' filter="url(#glow)"/>'
        f'<rect x="{mx - ms / 2}" y="{my - ms / 2}" width="{ms}" height="{ms}" rx="6" fill="url(#mark)" stroke="#000"'
        ' stroke-width="2"/></g>'
        f'<g transform="translate({mx - 12} {my - 12}) scale(.5)" fill="#14204a">{spark}</g>'
    )
    return card_svg(body, defs)


# 复制器：后面一张（淡）、前面一张；加号
COPY = (
    '<rect x="4" y="3" width="24" height="31" rx="3" opacity=".5"/><rect x="17" y="13" width="26" height="32" rx="3"/>'
)
COPY_PLUS = '<path fill="#2a2468" d="M28 21h4v5h5v4h-5v5h-4v-5h-5v-4h5z"/>'
# 进化：往上的箭头（上半截）
EVOLVE = '<path d="M24 2l14 13h-8v11H18V15h-8z"/>'

# 不是卡包的效果牌的卡图：发光的圆（176 见方）里一个图形（112 见方），48 网格的图形
GLYPHS = {
    # 快速升级：升级的箭头；初级快速升级：同一个箭头，银色的圆
    "level_up": (ICONS["level_up"], "#c8f8ff", "#6fe8ff", "#78dcff"),
    "level_up_low": (ICONS["level_up"], "#e8eef8", "#b8c6dc", "#a8b8d0"),
    # 对着目标用的效果牌（docs/design/art-direction.md 3.8）：复制器是叠着的两张牌，前面那张上一个加号（装备复制器是一把剑），
    # 颜色分低级（银）、高级（金）、装备（青）
    "copier_low": (COPY + COPY_PLUS, "#e8eef8", "#b8c6dc", "#a8b8d0"),
    "copier_high": (COPY + COPY_PLUS, "#ffe9b0", "#ffc25a", "#ffcf7a"),
    "equip_copier": (
        COPY + '<path fill="#2a2468" d="M29 17h4v13h3v3h-3v6h-4v-6h-3v-3h3z"/>',
        "#c8f8ff",
        "#6fe8ff",
        "#78dcff",
    ),
    # 进化：往上的箭头，下面一颗星（装备进化是一面盾）
    "evolution": (
        EVOLVE + '<path d="M24 29l3 6.2 6.8 1-4.9 4.8 1.2 6.8-6.1-3.2-6.1 3.2 1.2-6.8-4.9-4.8 6.8-1z"/>',
        "#d8ffc8",
        "#7ee06a",
        "#8ee87a",
    ),
    "equip_evolution": (EVOLVE + '<path d="M15 30h18v7c0 5-4 8-9 11-5-3-9-6-9-11z"/>', "#c8fff0", "#5ae0c0", "#6ae8c8"),
    # 置换：转圈的两个箭头
    "swap": (ICONS["refresh"], "#f0d8ff", "#c58aff", "#c99aff"),
    # 装备重铸：锤子和火星
    "equip_reforge": (
        '<g transform="rotate(-40 22 24)"><rect x="9" y="7" width="26" height="11" rx="2"/><rect x="19" y="17" width="6" height="28" rx="2"/></g>'
        '<path d="M39 29l2 4.5 4.5 2-4.5 2-2 4.5-2-4.5-4.5-2 4.5-2z"/>',
        "#ffe0c8",
        "#ff9a5a",
        "#ffa86f",
    ),
    # 蛋白粉：哑铃
    "protein": (
        '<rect x="3" y="16" width="6" height="16" rx="2"/><rect x="10" y="11" width="7" height="26" rx="2"/><rect x="17" y="21" width="14"'
        ' height="6"/><rect x="31" y="11" width="7" height="26" rx="2"/><rect x="39" y="16" width="6" height="16" rx="2"/>',
        "#ffd6cc",
        "#ff7a6a",
        "#ff8a7a",
    ),
    # 技能书：打开的书
    "skill_book": (
        '<path d="M3 11c7-2.6 14-1.4 19.5 2.6V42C17 38 10 37 3 39.2z"/><path d="M45 11c-7-2.6-14-1.4-19.5 2.6V42C31 38 38 37 45 39.2z"/>',
        "#fff2c0",
        "#ffd24a",
        "#ffdc6a",
    ),
    # 防御力场：盾，里面淡一圈
    "force_field": (
        '<path d="M24 3l18 6.5V22c0 11.5-7.4 19.6-18 23.5C13.4 41.6 6 33.5 6 22V9.5z"/>'
        '<path fill="#2a2468" opacity=".3" d="M24 10l11 4v8.4c0 7.6-4.6 12.8-11 15.6-6.4-2.8-11-8-11-15.6V14z"/>',
        "#fff6d8",
        "#ffe08a",
        "#ffe49a",
    ),
    # 见机行事：骰子
    "seize_chance": (
        '<rect x="6" y="6" width="36" height="36" rx="7"/><g fill="#2a2468"><circle cx="15" cy="15" r="3.5"/><circle cx="24" cy="24" r="3.5"/>'
        '<circle cx="33" cy="33" r="3.5"/><circle cx="33" cy="15" r="3.5"/><circle cx="15" cy="33" r="3.5"/></g>',
        "#c8f4ff",
        "#5ad4f0",
        "#6adcf4",
    ),
    # 全知之眼：眼睛
    "all_seeing_eye": (ICONS["eye"], "#ecd8ff", "#b87aff", "#c08aff"),
    # 呼朋引伴：三个人
    "call_friends": (
        '<circle cx="24" cy="12" r="6.5"/><path d="M12.5 36c0-7.4 5-12.5 11.5-12.5S35.5 28.6 35.5 36v4h-23z"/><circle cx="9.5" cy="18.5" r="4.6"/>'
        '<path d="M1.5 38.5c0-6 3.4-10 8.2-10 1.9 0 3.5.6 4.7 1.6-1.6 2.1-2.5 4.8-2.6 7.6v.8z"/><circle cx="38.5" cy="18.5" r="4.6"/>'
        '<path d="M46.5 38.5c0-6-3.4-10-8.2-10-1.9 0-3.5.6-4.7 1.6 1.6 2.1 2.5 4.8 2.6 7.6v.8z"/>',
        "#ffd8ec",
        "#ff8ac8",
        "#ff9ad0",
    ),
}


# 特殊事件的图标：同效果牌的画法，青色的圆；魔鬼交易、精英是红的
EVENT_TEAL = ("#c8fff6", "#4fd1c5", "#5ee0d2")
EVENT_RED = ("#ffd6cc", "#ff5a4a", "#ff7a62")
EVENT_GLYPHS = {
    # 补给：一个箱子，十字的捆带
    "supply": (
        '<path d="M8 10h32l3 7H5z"/><rect x="5" y="18" width="38" height="25" rx="3"/>'
        '<path fill="#2a2468" d="M22 10h4v33h-4zM5 27h38v4H5z" opacity=".55"/>',
        *EVENT_TEAL,
    ),
    # 复制：叠着的两张牌，前面那张上一个加号（同复制器）
    "copy": (COPY + COPY_PLUS, *EVENT_TEAL),
    # 特训：一把剑，旁边往上的箭头
    "training": (
        '<path d="M18 31V8l3.5-6L25 8v23z"/><path d="M11 30h21v4.5H11z"/><path d="M19 34h5v8h-5z"/><circle cx="21.5" cy="44" r="3"/>'
        '<path d="M38 13l7 8h-4.5v9h-5v-9H31z"/>',
        *EVENT_TEAL,
    ),
    # 变化：转圈的两个箭头（同置换）
    "change": (ICONS["refresh"], *EVENT_TEAL),
    # 熔炼：一团火
    "smelt": (
        '<path d="M24 2c1.6 8.4 13 12.6 13 25.4C37 37 31 45 24 45S11 37 11 27.4c0-6.4 3.2-10.6 6.6-13.4.2 5.2 2 8.6 4.4 9.8'
        '-1-8.6.2-15.2 2-21.8z"/><path fill="#2a2468" opacity=".4" d="M24 23c1.2 5.4 7 7.6 7 13.4 0 4.4-3.2 7.6-7 7.6s-7-3.2-7-7.6'
        'c0-4.4 3.4-7.4 7-13.4z"/>',
        *EVENT_TEAL,
    ),
    # 魔鬼交易：长角的脸
    "devil": (
        '<path d="M7 3c0 8.6 3.4 13 8.6 15C12.6 21 11 24.6 11 29c0 9.4 6 16 13 16s13-6.6 13-16c0-4.4-1.6-8-4.6-11'
        ' 5.2-2 8.6-6.4 8.6-15-4.2 5.2-9.2 7.4-13.6 7.4h-6.8C16.2 10.4 11.2 8.2 7 3z"/>'
        '<path fill="#2a2468" d="M15.5 27.5l7.5 3-1.2 3.2-6.6-2.4zM32.5 27.5l-7.5 3 1.2 3.2 6.6-2.4zM18 37.5h12l-6 4.5z"/>',
        *EVENT_RED,
    ),
    # 精英：长角的头盔
    "elite": (
        '<path d="M12 41V26.5C12 18 17 13 24 13s12 5 12 13.5V41l-5.6-2.8V32H17.6v6.2z"/>'
        '<path d="M12.4 25.6C6 24.6 3 19.6 3 13c3.2 3.2 6.4 4.8 10.2 5.4zM35.6 25.6C42 24.6 45 19.6 45 13c-3.2 3.2-6.4 4.8-10.2 5.4z"/>'
        '<path fill="#2a2468" d="M17 25.5h14v3.6H17zM22.4 14h3.2v11h-3.2z" opacity=".6"/>',
        *EVENT_RED,
    ),
}


def glyph_svg(body: str, fill: str, glow: str, ring: str) -> str:
    """176 见方的发光圆，图形放大到 112 见方；四周留空给外发光（256 见方）"""
    defs = (
        '<radialGradient id="disc" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#78dcff" stop-opacity=".4"/>'
        '<stop offset=".66" stop-color="#281e6e" stop-opacity=".7"/><stop offset="1" stop-color="#281e6e" stop-opacity=".7"/>'
        "</radialGradient>"
        '<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="8"/></filter>'
        '<filter id="soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="5"/></filter>'
    )
    k = 112 / 48
    shape = f'<g transform="translate({128 - 56} {128 - 56}) scale({k})">{body}</g>'
    content = (
        f'<circle cx="128" cy="128" r="88" fill="{ring}" opacity=".45" filter="url(#glow)"/>'
        '<circle cx="128" cy="128" r="88" fill="url(#disc)"/>'
        f'<circle cx="128" cy="128" r="88" fill="none" stroke="{ring}" stroke-opacity=".55" stroke-width="3"/>'
        f'<g fill="{glow}" opacity=".8" filter="url(#soft)">{shape}</g>'
        f'<g fill="{fill}">{shape}</g>'
    )
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256"><defs>{defs}</defs>{content}</svg>'


def main() -> None:
    out = REPO / "assets" / "ui" / "adventure"
    for name, text in ICONS64.items():
        svg_to_png(text, out / f"{name}.png", zoom=2)
    card = REPO / "assets" / "ui" / "card"
    svg_to_png(item_back(), card / "item_back.png", ZOOM)
    svg_to_png(item_front(), card / "item_front.png", ZOOM)
    items = REPO / "assets" / "ui" / "items"
    for name, (body, fill, glow, ring) in GLYPHS.items():
        svg_to_png(glyph_svg(body, fill, glow, ring), items / f"{name}.png")
    events = REPO / "assets" / "ui" / "events"
    for name, (body, fill, glow, ring) in EVENT_GLYPHS.items():
        svg_to_png(glyph_svg(body, fill, glow, ring), events / f"{name}.png")
    print(f"冒险模式：{len(ICONS64)} 个图标、效果牌的卡面、{len(GLYPHS)} 张卡图、{len(EVENT_GLYPHS)} 个事件的图标")


if __name__ == "__main__":
    main()
