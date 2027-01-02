import json,sys
import numpy as np
from collections import Counter,defaultdict
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import base,load,strikers,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
E=Engine(str(REPO/"data/cards.json"),(REPO/"data/awakened.json").read_text()); ix={c:i for i,c in enumerate(E.ids())}
T=[r for run in("oB16","oB18") for r in load(run) if r["t"]=="turn" and r["lineup"] and r["turn"]>=6 and all(c=="" or c in ix for u in r["lineup"] for c in u)]
for r in T: r["route"]=A.route(r); r["f"]=A.FINE[A.fine(r)]
def enc(Z):
    X=np.full((len(Z),7,2),-1,np.int32)
    for i,l in enumerate(Z):
        for k,(u,e) in enumerate(l): X[i,k]=ix[u],ix.get(e or "",-1)
    return X
rng=np.random.default_rng(7)
def pick(S,n): return [S[i] for i in rng.choice(len(S),min(n,len(S)),replace=False)]
print("一、把阵容里一个人换成对策卡（接原来的装备，放前两位，换掉谁、放第几位取对腐蚀最好的）")
for lo,hi in((9,12),(13,16),(17,20)):
    S=[r for r in T if lo<=r["turn"]<=hi]; P=enc([r["lineup"] for r in pick([r for r in S if r["f"]=="腐蚀"],250)]); Q=enc([r["lineup"] for r in pick([r for r in S if r["f"]!="腐蚀"],250)])
    for who in("狂暴","集结"):
        me=[r["lineup"] for r in pick([r for r in S if r["f"]==who],120)]
        if len(me)<20: print(lo,hi,who,"太少",len(me)); continue
        a=np.asarray(E.cross(enc(me),P)).mean(1); b=np.asarray(E.cross(enc(me),Q)).mean(1); s=f"第{lo}–{hi}回合 {who}({len(me)}) 原样：对腐蚀{a.mean():.0%} 对其他{b.mean():.0%}"
        for c in("snow_yak","vajra_arhat","pure_sage","temple_guard"):
            g=[];h=[]
            for l in me:
                opt=[]
                for k in range(len(l)):
                    if l[k][0].endswith("_awakened"): continue
                    rest=[u for i,u in enumerate(l) if i!=k]
                    for at in(0,1): opt.append([*rest[:at],[c,l[k][1]],*rest[at:]])
                X=enc(opt); v=np.asarray(E.cross(X,P[:125])).mean(1); j=int(v.argmax()); g.append(np.asarray(E.cross(X[j:j+1],P[125:])).mean()); h.append(np.asarray(E.cross(X[j:j+1],Q)).mean())
            s+=f" | {name(c)} {np.mean(g):.0%}/{np.mean(h):.0%}"
        print(s)
print("二、协战：价值差一成内，协战张数不同的两家，多的那家胜率；和同价值下多带一张的好处")
O=[r for r in T]; 
for run in("old_b","oB16"):
    R=[r for r in load(run) if r["t"]=="turn" and r["lineup"]]
    for lo,hi in((4,6),(7,10),(11,15),(16,99)):
        w=defaultdict(list)
        for x,y,p in A.fights(R,range(lo,hi+1)):
            m,n=min(len(strikers(x)),2),min(len(strikers(y)),2)
            if m!=n and .9<x["value"]/max(y["value"],1)<1.1:
                if m<n: m,n,p=n,m,1-p
                w[m,n].append(p)
        k=Counter(min(len(strikers(r)),3) for r in R if lo<=r["turn"]<=hi); z=sum(k.values())
        ed=A.edge(R,range(lo,hi+1)); rk=sorted(ed,key=lambda c:-ed[c][0])
        print(run,f"{lo}–{hi} 带0/1/2/3+ "+"/".join(f"{k[i]/z:.0%}" for i in range(4)),"胜率"," ".join(f"{m}对{n}:{np.mean(v):.0%}({len(v)})" for (m,n),v in sorted(w.items())),"|"," ".join(f"{name(c)}{ed[c][0]:+.0%}±{2*ed[c][1]:.0%} 第{rk.index(c)+1}/{len(rk)}" for c in("kunai","ninja","phantom_blade") if c in ed))
