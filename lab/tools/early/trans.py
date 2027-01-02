import numpy as np
from collections import defaultdict
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import load
for run in("old_fond","new_fond"):
    T=[r for r in load(run) if r["t"]=="turn" and r["lineup"]]; W=defaultdict(list); S=defaultdict(list); N=defaultdict(set)
    for r in T:
        b=next((i for i,z in enumerate(((1,5),(6,10),(11,15),(16,99))) if z[0]<=r["turn"]<=z[1]))
        W[r["p"],b].append({"win":1,"loss":0,"draw":.5}[r["result"]]); N[r["p"]].add((r["seed"],r["swap"],r["seat"])); r["route"]=A.route(r); S[r["p"],b].append(r["route"])
    print(run)
    for p in sorted(N): print(f"  {p:28s} 席{len(N[p])} 胜率 1–5/6–10/11–15/16起 "+" ".join(f"{np.mean(W[p,b]):.0%}({len(W[p,b])})" for b in range(4))," 走腐蚀 "+"/".join(f"{np.mean([x==0 for x in S[p,b]]):.0%}" for b in range(4))+"  走狂暴 "+"/".join(f"{np.mean([x==1 for x in S[p,b]]):.0%}" for b in range(4)))
