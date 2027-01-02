"""混桌：每种人机的名次、各阶段胜率、走腐蚀的比例、几张常看的牌。参数：明细的名字"""
import sys
from collections import defaultdict
import numpy as np
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import base, load, strikers

BANDS = ((6, 10), (11, 15), (16, 99))
for run in sys.argv[1:]:
    rows = load(run)
    end, turn = defaultdict(list), defaultdict(list)
    for r in rows:
        if r["t"] == "end":
            end[r["p"]].append(r)
        elif r["lineup"] and r["turn"] >= 6:
            r["route"] = A.route(r)
            r["f"] = A.FINE[A.fine(r)]
            turn[r["p"]].append(r)
    print(f"== {run}  名次 前四 | 胜率 6–10/11–15/16起 | 腐蚀·狂暴 同 | 16起：集结 协战0/2+ 石化之眼 美杜莎 幻灵刀客 苦无")
    for p, e in sorted(end.items(), key=lambda kv: np.mean([r["rank"] for r in kv[1]])):
        k = np.array([r["rank"] for r in e])
        by = [[r for r in turn[p] if a <= r["turn"] <= b] for a, b in BANDS]
        win = "/".join(f"{np.mean([{'win': 1, 'loss': 0, 'draw': 0.5}[r['result']] for r in b]):.0%}" for b in by)
        cor = "/".join(f"{np.mean([r['f'] == '腐蚀' for r in b]):.0%}·{np.mean([r['f'] == '狂暴' for r in b]):.0%}" for b in by)
        late = by[2]
        n = np.array([len(strikers(r)) for r in late])
        sets = [{base(c) for u in r["lineup"] for c in u if c} for r in late]
        has = " ".join(f"{np.mean([c in s for s in sets]):.0%}" for c in ("petrifying_eye", "medusa", "phantom_blade", "kunai"))
        print(f"{k.mean():.2f} ±{k.std() / len(k) ** 0.5:.2f} {np.mean(k <= 4):.0%} | {win} | {cor} | {np.mean([r['f'] == '集结' for r in late]):.0%} {np.mean(n == 0):.0%}/{np.mean(n >= 2):.0%} {has}  {p} ({len(k)})")
