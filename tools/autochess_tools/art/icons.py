"""图标：种族、时机，以及界面用的几个通用图标。48 网格的实心剪影，颜色用 currentColor。

导出 PNG 到 assets/ui/icons/：
- <id>.png：白色剪影，在 Godot 里用 modulate 上色；
- <id>_outline.png：白色剪影加黑色描边，直接压在卡图上用（同样用 modulate 上色，描边保持黑色），只有种族和时机图标有；
- 下拉箭头不单独导出，ui.py 用它生成主题里的箭头。

用法：just art
"""

import math

from autochess_tools.art.render import svg_to_png
from autochess_tools.data import REPO

SWORD = (
    '<path d="M20.6 7.5 24-1.5l3.4 9V33h-6.8z"/><rect x="12.5" y="32" width="23" height="6" rx="2"/>'
    '<rect x="21.6" y="37.5" width="4.8" height="8" rx="1.2"/><circle cx="24" cy="47.6" r="3.4"/>'
)


def gear(teeth: int = 8, outer: float = 21.5, inner: float = 16.5, hole: float = 6.5) -> str:
    """齿轮：齿顶、齿根各一圈，中间一个圆孔（evenodd 挖空）"""
    points = []
    for i in range(teeth):
        a = 2 * math.pi * i / teeth
        for angle, r in [(a - 0.34, inner), (a - 0.2, outer), (a + 0.2, outer), (a + 0.34, inner)]:
            points.append(f"{24 + r * math.cos(angle):.2f} {24 + r * math.sin(angle):.2f}")
    ring = "M" + " L".join(points) + "Z"
    circle = f"M{24 + hole} 24a{hole} {hole} 0 1 0 {-2 * hole} 0a{hole} {hole} 0 1 0 {2 * hole} 0z"
    return f'<path fill-rule="evenodd" d="{ring} {circle}"/>'


# 问号（24 网格，未知的装备、看不到的牌）
QUESTION = (
    '<path d="M11.07 12.85c.77-1.39 2.25-2.21 3.11-3.44.91-1.29.4-3.7-2.18-3.7-1.69 0-2.52 1.28-2.87 2.34L6.54 6.96'
    "C7.25 4.83 9.18 3 11.99 3c2.35 0 3.96 1.07 4.78 2.41.7 1.15 1.11 3.3.03 4.9-1.2 1.77-2.35 2.31-2.97 3.45"
    '-.25.46-.35.76-.35 2.24h-2.89c-.01-.78-.13-2.05.49-3.15zM14 20c0 1.1-.9 2-2 2s-2-.9-2-2 .9-2 2-2 2 .9 2 2z"/>'
)


def _x2(body: str) -> str:
    """24 网格的图标放到 48 网格"""
    return f'<g transform="scale(2)">{body}</g>'


ICONS = {
    # 人族：燕尾旗
    "human": '<circle cx="11" cy="5.5" r="3.2"/><rect x="9.4" y="7" width="3.2" height="37" rx="1.2"/>'
    '<path d="M12.6 9.5c6-2.6 11.6 2.2 17.6.2 3.4-1.1 6.4-2.2 9.6-1.4l-5.6 8.2 5.6 8.6c-3.6-.6-6.8.6-10.2 1.6'
    '-6 1.8-11.2-2.6-17 0z"/>',
    # 动物：带爪的兽掌
    "beast": '<path d="M24 25.5c6.6 0 13 7.2 12.3 12.6-.6 4.6-5.3 5.4-8.6 4.4-1.4-.4-2.4-.8-3.7-.8s-2.3.4-3.7.8'
    'c-3.3 1-8-.2-8.6-4.4C11 32.7 17.4 25.5 24 25.5z"/>'
    '<ellipse cx="10.5" cy="22" rx="4.2" ry="5.4" transform="rotate(-24 10.5 22)"/>'
    '<ellipse cx="18.6" cy="14.6" rx="4.3" ry="5.8" transform="rotate(-8 18.6 14.6)"/>'
    '<ellipse cx="29.4" cy="14.6" rx="4.3" ry="5.8" transform="rotate(8 29.4 14.6)"/>'
    '<ellipse cx="37.5" cy="22" rx="4.2" ry="5.4" transform="rotate(24 37.5 22)"/>'
    '<path d="M6.2 16.2 4.6 9.4l5 4.6zM15.6 8.6l1.2-7 2.8 6.6zM32.4 8.6l-1.2-7-2.8 6.6zM41.8 16.2l1.6-6.8-5 4.6z"/>',
    # 神族：一对翅膀加光环
    "divine": '<path fill="none" stroke="currentColor" stroke-width="3" d="M15.5 8.5c0-2.4 3.8-4 8.5-4s8.5 1.6 8.5 4'
    '-3.8 4-8.5 4-8.5-1.6-8.5-4z"/>'
    '<path d="M22 21.5C18 15 9.6 12.6 2.5 15.8c3.2.8 5 2.2 6 3.8-3.6-.2-6 1-7.3 3.4 3.2-.4 5.6 0 7.6 1.4-2.8.8'
    '-4.6 2.6-5.2 5.2 3-1.4 6-1.6 8.8-.8-1.6 1.4-2.4 3.4-2.2 6 3.4-3 8.6-5.8 13.8-6.6z"/>'
    '<path d="M26 21.5C30 15 38.4 12.6 45.5 15.8c-3.2.8-5 2.2-6 3.8 3.6-.2 6 1 7.3 3.4-3.2-.4-5.6 0-7.6 1.4 2.8.8'
    ' 4.6 2.6 5.2 5.2-3-1.4-6-1.6-8.8-.8 1.6 1.4 2.4 3.4 2.2 6-3.4-3-8.6-5.8-13.8-6.6z"/>',
    # 精灵：蝴蝶翅膀
    "elf": '<path d="M22.4 22.6C19.6 12.4 11 5 5.2 7.4 1.6 9 2 15.2 5.4 19.2c3 3.4 9.4 4.8 17 3.4z"/>'
    '<path d="M22.6 25.4c-7.4-.6-13.2 2.6-14.4 7.6-1 4.4 2.4 8.6 6.8 7.4 4.6-1.2 7.6-8 7.6-15z"/>'
    '<path d="M25.6 22.6C28.4 12.4 37 5 42.8 7.4c3.6 1.6 3.2 7.8-.2 11.8-3 3.4-9.4 4.8-17 3.4z"/>'
    '<path d="M25.4 25.4c7.4-.6 13.2 2.6 14.4 7.6 1 4.4-2.4 8.6-6.8 7.4-4.6-1.2-7.6-8-7.6-15z"/>'
    '<rect x="22.6" y="16" width="2.8" height="22" rx="1.4"/>'
    '<path fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"'
    ' d="M23.4 16.6c-.8-4-2.6-6.6-5-8M24.6 16.6c.8-4 2.6-6.6 5-8"/>',
    # 自然：叶子
    "nature": '<path fill-rule="evenodd" d="M7.5 41C5.8 24.6 17.6 8.6 42.5 5.5 42.8 30 28.4 42.6 7.5 41zm3.4-2.6'
    'c6.4-8.8 14-16.4 24-23.4l-1.6-1.8C23.2 20 15.6 27.8 9.2 36.6z"/>',
    # 财宝：钱币（外圈、内环、镂空星纹）
    "treasure": '<path fill-rule="evenodd" d="M24 3a21 21 0 1 1 0 42 21 21 0 0 1 0-42zm0 4.4a16.6 16.6 0 1 0 0 33.2'
    " 16.6 16.6 0 0 0 0-33.2zm0 2.6a14 14 0 1 1 0 28 14 14 0 0 1 0-28zM24 13.2l-3.3 7-7.6.8 5.7 5.2-1.6 7.5"
    ' 6.8-3.9 6.8 3.9-1.6-7.5 5.7-5.2-7.6-.8z"/>',
    # 战前：沙漏
    "pre_battle": '<path d="M9 3h30v4.4h-3.2c0 7.6-5.2 12.2-8.6 16.6 3.4 4.4 8.6 9 8.6 16.6H39V45H9v-4.4h3.2'
    'c0-7.6 5.2-12.2 8.6-16.6-3.4-4.4-8.6-9-8.6-16.6H9z"/>'
    '<path fill="#000" fill-opacity=".45" d="M16.4 7.4h15.2c-.2 3.2-1.6 5.8-3.4 8.2h-8.4c-1.8-2.4-3.2-5-3.4-8.2z'
    'M24 30.4c2.6 2.6 6.4 6 7 10.2H17c.6-4.2 4.4-7.6 7-10.2z"/>',
    # 入场：箭头进入门框
    "on_enter": '<path d="M24 4h17a3 3 0 0 1 3 3v34a3 3 0 0 1-3 3H24v-5h15V9H24z"/><path d="M3 21h18v-8l13 11-13 11v-8H3z"/>',
    # 交战：交叉双剑
    "on_engage": f'<g transform="translate(24 24) scale(.9) translate(-24 -24) rotate(45 24 24)">{SWORD}</g>'
    f'<g transform="translate(24 24) scale(.9) translate(-24 -24) rotate(-45 24 24)">{SWORD}</g>',
    # 通用：返回、关闭、锁、搜索、跳过、对号、齿轮（菜单、设置）、继续、下拉箭头
    "back": '<path d="M31 6 13 24l18 18 4-4-14-14 14-14z"/>',
    "forward": '<path d="M17 6 35 24 17 42l-4-4 14-14-14-14z"/>',
    "close": '<path d="M12 8 24 20 36 8l4 4-12 12 12 12-4 4-12-12-12 12-4-4 12-12L8 12z"/>',
    "lock": '<path fill-rule="evenodd" d="M14 20v-6a10 10 0 0 1 20 0v6h3a3 3 0 0 1 3 3v18a3 3 0 0 1-3 3H11a3 3 0 0 1'
    '-3-3V23a3 3 0 0 1 3-3zm5 0h10v-6a5 5 0 0 0-10 0z"/>',
    "search": '<path fill-rule="evenodd" d="M20 4a16 16 0 0 1 12.6 25.8l10.8 10.8-2.8 2.8-10.8-10.8A16 16 0 1 1 20 4z'
    'm0 4a12 12 0 1 0 0 24 12 12 0 0 0 0-24z"/>',
    "skip": '<path d="M6 10l16 14-16 14zM24 10l16 14-16 14zM40 10h4v28h-4z"/>',
    "check": '<path d="M18 32.4 9.6 24l-2.8 2.8L18 38 42 14l-2.8-2.8z"/>',
    "gear": gear(),
    "play": '<path d="M14 8v32l26-16z"/>',
    "chevron_down": '<path d="M10 16l14 14 14-14 3.5 3.5L24 37 6.5 19.5z"/>',
    # 商店页面（样稿 mockups/shop.js 的 ICON，24 网格放大 2 倍）：刷新、开着的锁、升级、查看对手、冒险事件（罗盘）、
    # 整理手牌、牌库（一叠牌）、收起 / 展开商店（fold_up、fold_down）
    "refresh": _x2(
        '<path d="M17.65 6.35A7.96 7.96 0 0 0 12 4a8 8 0 1 0 7.73 10h-2.08A6 6 0 1 1 12 6c1.66 0 3.14.69 4.22 1.78L13 11h7V4z"/>'
    ),
    # 回放这一场（战斗的结果画面）：绕一圈的箭头，中间一个播放的三角
    "replay": _x2('<path d="M12 5V1L7 6l5 5V7a6 6 0 1 1-6 6H4a8 8 0 1 0 8-8z"/><path d="M10 9.6v6.8l5.4-3.4z"/>'),
    # 设置里的声音：喇叭，静音时划掉
    "sound": _x2(
        '<path d="M3 9v6h4l5 5V4L7 9zM16.5 12A4.5 4.5 0 0 0 14 8v8a4.5 4.5 0 0 0 2.5-4zM14 3.2v2.1a7 7 0 0 1 0 13.4v2.1'
        'a9 9 0 0 0 0-17.6z"/>'
    ),
    "sound_off": _x2(
        '<path d="M3 9v6h4l5 5V4L7 9z"/><path d="M21.5 9.4 20.1 8l-2.6 2.6L14.9 8l-1.4 1.4 2.6 2.6-2.6 2.6 1.4 1.4 2.6-2.6 2.6 2.6 1.4-1.4-2.6-2.6z"/>'
    ),
    "unlock": _x2(
        '<path d="M9.5 10V7a2.5 2.5 0 0 1 5 0h2.5a5 5 0 0 0-10 0v3H5.5A1.5 1.5 0 0 0 4 11.5v9A1.5 1.5 0 0 0 5.5 22h13'
        'a1.5 1.5 0 0 0 1.5-1.5v-9a1.5 1.5 0 0 0-1.5-1.5z"/>'
    ),
    "level_up": _x2('<path d="M12 2 3 11h5.5v4h7v-4H21zM8.5 17h7v2h-7zm0 3h7v2h-7z"/>'),
    "eye": _x2(
        '<path d="M12 4.5C7 4.5 2.7 7.6 1 12c1.7 4.4 6 7.5 11 7.5s9.3-3.1 11-7.5c-1.7-4.4-6-7.5-11-7.5zM12 17a5 5 0 1 1 0-10'
        ' 5 5 0 0 1 0 10zm0-8a3 3 0 1 0 0 6 3 3 0 0 0 0-6z"/>'
    ),
    "compass": _x2('<path d="M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm2.2 12.2L6 18l3.8-8.2L18 6z"/>'),
    "sort": _x2('<path d="M3 5h18v2.5H3zm0 5.75h12v2.5H3zM3 16.5h6V19H3zM17 13h2.5v5H22l-3.75 4-3.75-4H17z"/>'),
    "deck": _x2('<path d="M8 2h11a2 2 0 0 1 2 2v14h-2V4H8z"/><rect x="3" y="6" width="13.5" height="16" rx="2"/>'),
    "fold_up": _x2('<path d="M7.4 15.4 12 10.8l4.6 4.6L18 14l-6-6-6 6z"/>'),
    "fold_down": _x2('<path d="M7.4 8.6 12 13.2l4.6-4.6L18 10l-6 6-6-6z"/>'),
    # 冒险模式（样稿 mockups/adventure/adventure.js）：星光（效果牌的记号、"打开"、"觉醒"）、对手的强弱（普通是交叉的剑、
    # 强敌是角盔、精英是王冠）、保存并退出、主菜单、阵容码、放不了、重来
    "spark": _x2('<path d="M12 1.5l2.6 7.9 7.9 2.6-7.9 2.6-2.6 7.9-2.6-7.9L1.5 12l7.9-2.6z"/>'),
    "tier_normal": _x2(
        '<path d="M6.9 3 3 6.9l7.2 7.2-2.4 2.4-1.5-1.5-1.4 1.4 2.3 2.3L4 20.6 5.4 22l3.2-3.2 2.3 2.3 1.4-1.4-1.5-1.5'
        ' 2.4-2.4L20 22l2-2zM14.5 9.6 17 7l-1-4h4v4l-2.6 2.6z"/>'
    ),
    "tier_strong": '<g transform="scale(.75)"><path d="M20 44V30c0-8 5.5-13 12-13s12 5 12 13v14l-6-3v-7h-12v7z"/>'
    '<path d="M20 29c-6-1-9-6-9-12 3 3 6 4.5 9.5 5M44 29c6-1 9-6 9-12-3 3-6 4.5-9.5 5"/></g>',
    "tier_elite": '<g transform="scale(.75)"><path d="M17 41 14 22l9.5 8L32 16l8.5 14 9.5-8-3 19z"/>'
    '<rect x="17" y="43" width="30" height="6" rx="1.5"/></g>',
    "save": _x2(
        '<path d="M5 3h11l4 4v12a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V5a2 2 0 0 1 1-2zm2 2v5h9V5zm5 8a3 3 0 1 0 0 6 3 3 0 0 0 0-6z"/>'
    ),
    "home": _x2('<path d="M12 3 2 12h3v8h5v-6h4v6h5v-8h3z"/>'),
    "code": _x2('<path d="M8.6 7 3.6 12l5 5 1.4-1.4L6.4 12 10 8.4zm6.8 0L14 8.4l3.6 3.6-3.6 3.6 1.4 1.4 5-5z"/>'),
    # 对局记录：标记"留着"（实心的书签）和没标记的（空心的），打开文件夹，分享，记录（一页写了几行）
    "keep": _x2('<path d="M6 2h12a1 1 0 0 1 1 1v19l-7-4.5L5 22V3a1 1 0 0 1 1-1z"/>'),
    "keep_off": _x2(
        '<path fill-rule="evenodd" d="M6 2h12a1 1 0 0 1 1 1v19l-7-4.5L5 22V3a1 1 0 0 1 1-1zm1 2v14.3l5-3.2 5 3.2V4z"/>'
    ),
    "folder": _x2('<path d="M2 6a2 2 0 0 1 2-2h5.2l2 2.5H20a2 2 0 0 1 2 2V18a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z"/>'),
    "share": _x2(
        '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/>'
        '<path fill="none" stroke="currentColor" stroke-width="2" d="M8.7 10.6 15.3 6.4M8.7 13.4l6.6 4.2"/>'
    ),
    "record": _x2('<path fill-rule="evenodd" d="M5 2h10l4 4v16H5zm3 4v2h5V6zm0 4v2h8v-2zm0 4v2h8v-2z"/>'),
    # 对手的信息的三种看法（冒险的难度）：前一半（一张实心的牌、一张空心带问号的牌）、装备未知（装备的六边形框里一个问号）、
    # 顺序未知（交叉的箭头）
    "view_half": _x2(
        '<rect x="2" y="4" width="8.6" height="16" rx="1.6"/>'
        '<path fill-rule="evenodd" d="M14.6 4h5.8a1.6 1.6 0 0 1 1.6 1.6v12.8a1.6 1.6 0 0 1-1.6 1.6h-5.8a1.6 1.6 0 0 1-1.6-1.6'
        'V5.6A1.6 1.6 0 0 1 14.6 4zm.2 1.8v12.4h5.4V5.8z"/>'
        f'<g transform="translate(17.5 12) scale(.36) translate(-12 -12.5)">{QUESTION}</g>'
    ),
    "view_equip": _x2(
        '<path fill-rule="evenodd" d="M12 1.5 21.1 6.75v10.5L12 22.5 2.9 17.25V6.75zm0 2.3L4.9 7.9v8.2l7.1 4.1 7.1-4.1V7.9z"/>'
        f'<g transform="translate(12 12) scale(.5) translate(-12 -12.5)">{QUESTION}</g>'
    ),
    "view_order": _x2(
        '<path d="M10.59 9.17 5.41 4 4 5.41l5.17 5.17zM14.5 4l2.04 2.04L4 18.59 5.41 20 17.96 7.46 20 9.5V4zm.33 9.41-1.41 1.41'
        ' 3.13 3.13L14.5 20H20v-5.5l-2.04 2.04z"/>'
    ),
    # 关卡开场的文字（教学关：开场的框顶上、布阵页上再看的按钮）：翻开的书
    "intro": _x2(
        '<path fill-rule="evenodd" d="M12 6.4C9.6 4.7 5.6 4.5 1.5 5.5v14c4.1-1 8.1-.8 10.5.9 2.4-1.7 6.4-1.9 10.5-.9v-14'
        "C18.4 4.5 14.4 4.7 12 6.4zM11.4 7v12.6h1.2V7zM3.8 8.6h5.8v1.4H3.8zm0 3.2h5.8v1.4H3.8zm0 3.2h5.8v1.4H3.8z"
        'm10.6-6.4h5.8v1.4h-5.8zm0 3.2h5.8v1.4h-5.8zm0 3.2h5.8v1.4h-5.8z"/>'
    ),
    # 更新公告（主菜单右上角、设置页最下面的版本号）：一卷展开的卷轴，上下两根卷轴杆，中间几行字
    "notes": _x2(
        '<path fill-rule="evenodd" d="M5 6h14v12H5zm3 2.6V10h8V8.6zm0 2.8v1.4h8v-1.4zm0 2.8v1.4h5.5v-1.4z"/>'
        '<path fill-rule="evenodd" d="M5 2.5h14a2 2 0 0 1 0 4H5a2 2 0 0 1 0-4zm0 1.2a.8.8 0 1 0 0 1.6.8.8 0 0 0 0-1.6z'
        'm14 0a.8.8 0 1 0 0 1.6.8.8 0 0 0 0-1.6z"/>'
        '<path fill-rule="evenodd" d="M5 17.5h14a2 2 0 0 1 0 4H5a2 2 0 0 1 0-4zm0 1.2a.8.8 0 1 0 0 1.6.8.8 0 0 0 0-1.6z'
        'm14 0a.8.8 0 1 0 0 1.6.8.8 0 0 0 0-1.6z"/>'
    ),
    # 调试（开发模式的控制台、对局记录里用过调试的标记）：一只虫子
    "debug": _x2(
        '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M7 11H3M7 15H2.5M7.6 18.6 4.5 21'
        'M17 11h4M17 15h4.5M16.4 18.6l3.1 2.4M10.6 4.2 9 1.8M13.4 4.2 15 1.8"/>'
        '<path fill-rule="evenodd" d="M12 7.5c2.8 0 5 3 5 6.5s-2.2 7-5 7-5-3.5-5-7 2.2-6.5 5-6.5zm-.8 3.2v9.2h1.6v-9.2z"/>'
        '<circle cx="12" cy="6" r="2.8"/>'
    ),
}
## 压在卡图上的图标（种族、时机），要导出描边版
OUTLINED = ["human", "beast", "divine", "elf", "nature", "treasure", "pre_battle", "on_enter", "on_engage"]
## 只给 ui.py 当素材用，不导出
SOURCE_ONLY = ["chevron_down"]

SIZE = 96  # 导出尺寸：48 网格放大 2 倍
PAD = 4  # 描边版四周留的空（网格单位）


def svg(body: str, outline: bool) -> str:
    if not outline:
        return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" color="#fff" fill="#fff">{body}</svg>'
    view = f"{-PAD} {-PAD} {48 + 2 * PAD} {48 + 2 * PAD}"
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}">'
        '<defs><filter id="o" x="-20%" y="-20%" width="140%" height="140%">'
        '<feMorphology operator="dilate" radius="2.4"/></filter></defs>'
        f'<g filter="url(#o)" color="#000" fill="#000">{body}</g>'
        f'<g color="#fff" fill="#fff">{body}</g></svg>'
    )


def main() -> None:
    out = REPO / "assets" / "ui" / "icons"
    for name, body in ICONS.items():
        if name in SOURCE_ONLY:
            continue
        svg_to_png(svg(body, False), out / f"{name}.png", zoom=SIZE / 48)
        if name in OUTLINED:
            svg_to_png(svg(body, True), out / f"{name}_outline.png", zoom=SIZE / 48)
    print(f"图标：{len(ICONS) - len(SOURCE_ONLY)} 个，写到 {out.relative_to(REPO)}")


if __name__ == "__main__":
    main()
