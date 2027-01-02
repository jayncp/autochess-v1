import sys,json
import numpy as np
from collections import Counter,defaultdict
from pathlib import Path
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import base,load
from autochess_tools.data import name,REPO
T=[r for r in load("oB16") if r["t"]=="turn" and r["lineup"]]
for r in T: r["route"]=A.route(r); r["f"]=A.FINE[A.fine(r)]
print("全桌 oB16：回合段 狂暴占比 | 狂暴对别的(价值差一成内)胜率")
for lo,hi in((1,3),(4,6),(7,10),(11,15),(16,99)):
    S=[r for r in T if lo<=r["turn"]<=hi]; out=[]
    F=A.fights(T,range(lo,hi+1)); w=defaultdict(list)
    for a,b,p in F:
        if not .9<a["value"]/max(b["value"],1)<1.1: continue
        for x,y,z in((a,b,p),(b,a,1-p)):
            if x["f"]!=y["f"]: w[x["f"]].append(z)
    print(f"{lo}-{hi}",f"{np.mean([r['f']=='狂暴' for r in S]):.0%}"," ".join(f"{k}{np.mean(v):.0%}({len(v)})" for k,v in sorted(w.items()) if len(v)>=30))
from autochess_engine import Engine
E=Engine(str(REPO/"data/cards.json"),(REPO/"data/awakened.json").read_text()); ix={c:i for i,c in enumerate(E.ids())}
def enc(Z):
    X=np.full((len(Z),7,2),-1,np.int32)
    for i,l in enumerate(Z):
        for k,(u,e) in enumerate(l): X[i,k]=ix[u],ix.get(e or "",-1)
    return X
print("均衡（原规则原卡牌）：狂暴占比，对各路胜率")
for t in("5-4-33","6-4-44","6-5-50","7-5-66","7-5-85"):
    s=json.loads((Path("/tmp/bot-lab/assist/tiers_old")/f"{t}.json").read_text()); L=[s["pool"][i] for i,_ in s["mix"]]; w=np.array([x for _,x in s["mix"]]); w/=w.sum(); f=[]
    for l in L:
        r={"lineup":[[u,e or ""] for u,e in l]}; r["route"]=A.route(r); f.append(A.FINE[A.fine(r)])
    f=np.array(f); k=f=="狂暴"; M=np.asarray(E.cross(enc([l for l,z in zip(L,k) if z]),enc(L))); C=Counter()
    for l,z,v in zip(L,k,w):
        if z:
            for c in {base(c) for u in l for c in u if c}: C[c]+=v/w[k].sum()
    print(t,f"{w[k].sum():.0%}"," ".join(f"对{g}{(w[k]/w[k].sum())@M[:,f==g]@(w[f==g]/w[f==g].sum()):.0%}" for g in A.FINE if g!="狂暴" and w[f==g].sum()>.02),"| "+"、".join(f"{name(c)}{v:.0%}" for c,v in C.most_common(7)))
