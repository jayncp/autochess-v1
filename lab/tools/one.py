import sys
import numpy as np
from collections import Counter,defaultdict
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import load,strikers
from autochess_tools.data import name
for run in sys.argv[1:]:
    R=[r for r in load(run) if r["t"]=="turn" and r["lineup"]]
    for lo,hi in((4,6),(7,10),(11,15)):
        w=defaultdict(list)
        for x,y,p in A.fights(R,range(lo,hi+1)):
            m,n=min(len(strikers(x)),2),min(len(strikers(y)),2)
            if m!=n and .9<x["value"]/max(y["value"],1)<1.1:
                if m<n: m,n,p=n,m,1-p
                w[m,n].append(p)
        k=Counter(min(len(strikers(r)),2) for r in R if lo<=r["turn"]<=hi); z=sum(k.values()); ed=A.edge(R,range(lo,hi+1)); rk=sorted(ed,key=lambda c:-ed[c][0])
        print(f"{run:7}{lo}–{hi} 带0/1/2+ "+"/".join(f"{k[i]/z:.0%}" for i in range(3)),"胜率"," ".join(f"{m}对{n}:{np.mean(v):.0%}({len(v)})" for (m,n),v in sorted(w.items())),"|"," ".join(f"{name(c)}{ed[c][0]:+.0%} 第{rk.index(c)+1}/{len(rk)}" for c in("kunai","ninja","phantom_blade") if c in ed))
