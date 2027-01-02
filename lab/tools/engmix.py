import sys
import numpy as np
from collections import defaultdict
from autochess_tools.bots.estimate import combine
from autochess_tools.bots.report import base,load,CARDS
W={"win":1,"loss":0,"draw":.5}
for run in sys.argv[1:]:
    w=defaultdict(list); s=defaultdict(list); print("##",run,"16起：交战占比 它的胜率 虎王 玄凤 两张")
    for r in load(run):
        if r["t"]!="turn" or r["turn"]<16 or not r["lineup"] or not all(c=="" or base(c) in CARDS for u in r["lineup"] for c in u): continue
        e=sum("on_engage" in combine(u,q)["timings"] for u,q in r["lineup"])>len(r["lineup"])/2; h={base(c) for u in r["lineup"] for c in u if c}
        s[r["p"]].append((e,"tiger_king" in h,"phoenix" in h,{"tiger_king","phoenix"}<=h))
        if e: w[r["p"]].append(W[r["result"]])
    for p in sorted(s): m=np.mean(s[p],0); print(f"{m[0]:.0%} {np.mean(w[p]):.0%} {m[1]:.0%} {m[2]:.0%} {m[3]:.0%} {p}")
