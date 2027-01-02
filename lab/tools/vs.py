import sys
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import load,base
G={"snow_yak","vajra_arhat","pure_sage","legion_shield","golden_bell","temple_guard","shield_guard"}
R=[r for r in load(sys.argv[1]) if r["t"]=="turn" and r["lineup"] and r["turn"]>=10]
for r in R: r["route"]=A.route(r); r["f"]=A.FINE[A.fine(r)]; r["g"]=any(c and base(c) in G for u in r["lineup"] for c in u)
K={(r["seed"],r["swap"],r["turn"],r["seat"]):r for r in R}; w=defaultdict(lambda:defaultdict(list)); g=defaultdict(lambda:defaultdict(list)); st=defaultdict(list)
for r in R:
    f=K.get((r["seed"],r["swap"],r["turn"],r["foe"]))
    st[r["p"]].append(sum(r["ops"].values()))
    if not f: continue
    k=f["f"] if f["f"] in("腐蚀","集结") else "其他"
    w[r["p"]][k].append({"win":1,"loss":0,"draw":.5}[r["result"]]); g[r["p"]][k].append(r["g"])
print("10回合起 对腐蚀/对集结/对其他 胜率 | 带坚固减半牌的比例 同 | 步数")
for p in sorted(w): print(" / ".join(f"{np.mean(w[p][k]):.0%}({len(w[p][k])})" for k in("腐蚀","集结","其他")),"|","/".join(f"{np.mean(g[p][k]):.0%}" for k in("腐蚀","集结","其他")),f"| {np.median(st[p]):.0f}",p)
