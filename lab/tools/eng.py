"""交战流派：场上过半的人（合并装备后）有交战时机；占比、胜率、金甲虎王和九天玄凤"""
import sys
import numpy as np
from autochess_tools.bots.estimate import combine
from autochess_tools.bots.report import base,load,CARDS
def eng(l): return sum("on_engage" in combine(u,e)["timings"] for u,e in l)>len(l)/2
for run in sys.argv[1:]:
    R=[r for r in load(run) if r["t"]=="turn" and r["lineup"] and all(c=="" or base(c) in CARDS for u in r["lineup"] for c in u)]; end={(r["seed"],r["swap"],r["seat"]):r["rank"] for r in load(run) if r["t"]=="end"}; out=[]
    for lo,hi in((1,5),(6,10),(11,15),(16,99)):
        S=[r for r in R if lo<=r["turn"]<=hi]; k=[r for r in S if eng(r["lineup"])]; v=[{"win":1,"loss":0,"draw":.5}[r["result"]] for r in k]
        h=[{base(c) for u in r["lineup"] for c in u if c} for r in S]
        out.append(f"{lo}–{hi}: {len(k)/len(S):.0%} 胜{np.mean(v):.0%}"+(f" 虎王{np.mean(['tiger_king' in x for x in h]):.0%} 玄凤{np.mean(['phoenix' in x for x in h]):.0%} 两张{np.mean([{'tiger_king','phoenix'}<=x for x in h]):.0%}" if lo>=11 else ""))
    print(run," | ".join(out))
