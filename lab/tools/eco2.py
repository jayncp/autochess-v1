import sys
import numpy as np
from collections import defaultdict
from autochess_tools.bots.report import load
W=[0,1,2,3]
for run in sys.argv[1:]:
    R=load(run); G=defaultdict(list); z=np.zeros(4); n=0; L=defaultdict(int); dr=[]
    for r in R:
        if r["t"]=="turn": G[r["seed"],r["swap"],r["seat"]].append(r); L[r["seed"],r["swap"]]=max(L[r["seed"],r["swap"]],r["turn"]); dr.append(r["result"]=="draw")
    for v in G.values():
        v.sort(key=lambda r:r["turn"]); s=0
        for a in v:
            s=max(s,0)+1 if a["result"]=="win" else min(s,0)-1 if a["result"]=="loss" else 0
            g=W[min(abs(s),4)-1] if s else 0; w=a["result"]=="win"; z+=[min(3,(a["left"]+w+g)//10),w,g*(s>0),g*(s<0)]; n+=1
    print(f"{run:9} 一局{np.mean(list(L.values())):.1f}回合 平局{np.mean(dr):.1%} 每人每回合 利息{z[0]/n:.2f} 赢{z[1]/n:.2f} 连胜{z[2]/n:.2f} 连败{z[3]/n:.2f}")
