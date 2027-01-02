import json,sys
from collections import Counter
from pathlib import Path
import numpy as np
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import base,strikers,STRIKERS
from autochess_tools.data import name
D=Path("/tmp/bot-lab/assist")
acc={}
for t in ("5-4-33","6-4-44","6-5-50","7-5-66","7-5-85"):
    print("==",t)
    for arm in("old","new"):
        s=json.loads((D/f"tiers_{arm}"/f"{t}.json").read_text()); W=sum(w for _,w in s["mix"]); L=[(s["pool"][i],w/W) for i,w in s["mix"]]
        n=Counter(); c3=Counter(); R=np.zeros(len(A.FINE)); C=Counter(); H=Counter()
        for l,w in L:
            l=[[u,e or ""] for u,e in l]; r={"lineup":l}; k=strikers(r); n[min(len(k),3)]+=w
            for c in set(k): c3[c]+=w
            r["route"]=A.route(r); R[A.fine(r)]+=w
            for c in {base(c) for u in l for c in u if c}: C[c]+=w
            for u,e in l:
                if e=="kunai": H[base(u)]+=w
        acc.setdefault(arm,[]).append((n,c3,R))
        print(f" {arm} 轮{len(s['tops'])} 回应{s['tops'][-1]:.2f} 套{len(L)} 协战0/1/2/3+ "+"/".join(f"{n[k]:.0%}" for k in range(4)),"幻灵/忍者/苦无 "+"/".join(f"{c3[c]:.0%}" for c in STRIKERS),"\n     ",
          " ".join(f"{g}{x:.0%}" for g,x in zip(A.FINE,R) if x>.005),f"约{A.spread(list(R)):.1f}路","\n      最多 "+"、".join(f"{name(c)}{x:.0%}" for c,x in C.most_common(9)),"| 苦无 "+"、".join(f"{name(c)}{x:.0%}" for c,x in H.most_common(3)),"| 鞭眼将 "+"/".join(f"{C[c]:.0%}" for c in("tiger_tail_whip","king_cobra","general")))
print("== 五档平均")
for arm,v in acc.items():
    R=np.mean([x[2] for x in v],0); print(arm,"协战 "+"/".join(f"{np.mean([x[0][k] for x in v]):.0%}" for k in range(4)),"三张 "+"/".join(f"{np.mean([x[1][c] for x in v]):.0%}" for c in STRIKERS)," ".join(f"{g}{x:.0%}" for g,x in zip(A.FINE,R)),f"约{A.spread(list(R)):.2f}路，各档平均{np.mean([A.spread(list(x[2])) for x in v]):.2f}")
