"""固定一批均衡阵容，改几张牌的数，重打一遍、重求均衡，看各路占多少。只在原有阵容里重新分配，不会搜出新阵容。"""
import json,os,sys,copy,tempfile
os.environ["RAYON_NUM_THREADS"]="6"
from pathlib import Path
import numpy as np
from collections import Counter
from autochess_engine import Engine
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import base
from autochess_tools.data import REPO
D=Path("/tmp/bot-lab/assist")
RAW=json.loads((REPO/"data/cards.json").read_text()); AW=json.loads((REPO/"data/awakened.json").read_text())
def skills(c): return [c[k] for k in("skills_1","skills_2") if isinstance(c.get(k),dict)]
def scale(s,f,only=None,mn=0):
    def g(c):
        if only and base(c["id"]) not in only: return
        for d in skills(c):
            if s in d and isinstance(d[s],(int,float)): d[s]=max(mn,int(np.floor(d[s]*f+.5)))
        for k,p in (c.get("special_skills") or {}).items():
            if isinstance(p,dict) and p.get("skill")==s and "amount" in p: p["amount"]=max(1,int(np.floor(p["amount"]*f+.5)))
    return g
def clear(ids,n):
    def g(c):
        if base(c["id"]) in ids and "clear_skills" in (c.get("special_skills") or {}):
            if n: c["special_skills"]["clear_skills"]["count"]=max(1,c["special_skills"]["clear_skills"]["count"]-(2-n))
            else: del c["special_skills"]["clear_skills"]
    return g
BIG={"general","gryphon_knight","vanguard"}
V={"现在":[],"大将军集结6→4":[scale("rally",.67,{"general"})],"所有集结×0.75":[scale("rally",.75,mn=1)],"所有集结×0.5":[scale("rally",.5,mn=1)],
"石化之眼只清一位":[clear({"petrifying_eye"},1)],"美杜莎只清一位":[clear({"medusa"},1)],"两张都只清一位":[clear({"petrifying_eye","medusa"},1)],"石化之眼没有清除":[clear({"petrifying_eye"},0)],"美杜莎没有清除":[clear({"medusa"},0)],
"狂暴×1.25":[scale("rage",1.25)],"狂暴×1.5":[scale("rage",1.5)],"腐蚀×1.25":[scale("corrode",1.25)],"狂暴腐蚀×1.25":[scale("rage",1.25),scale("corrode",1.25)],
"两张只清一位+狂暴×1.25":[clear({"petrifying_eye","medusa"},1),scale("rage",1.25)],
"集结×0.75+两张只清一位":[scale("rally",.75,mn=1),clear({"petrifying_eye","medusa"},1)]}
def solve(M,T=3000):
    n=len(M); r=np.zeros(n); tot=np.zeros(n); P=M-.5
    for t in range(1,T+1):
        x=r/r.sum() if r.sum()>0 else np.full(n,1/n)
        u=P@x; r=np.maximum(r+u-x@u,0); tot+=t*x
    return tot/tot.sum()
pools={}
for t in("5-4-33","6-5-50","7-5-66","7-5-85"):
    L={}
    for arm in("new","old"):
        s=json.loads((D/f"tiers_{arm}/{t}.json").read_text())
        for i,w in s["mix"]: L[json.dumps(s["pool"][i])]=1
        for i in s["tops"][-1:] and range(len(s["pool"])-250,len(s["pool"])): L[json.dumps(s["pool"][i])]=1
    L=[json.loads(x) for x in L]; rng=np.random.default_rng(1)
    if len(L)>1400: L=[L[i] for i in rng.choice(len(L),1400,replace=False)]
    f=[]
    for l in L:
        r={"lineup":[[u,e or ""] for u,e in l]}; r["route"]=A.route(r); f.append(A.fine(r))
    pools[t]=(L,np.array(f))
pick=sys.argv[1:]
for k,fs in V.items():
    if pick and k not in pick: continue
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW)
    for c in a+b:
        for g in fs: g(c)
    with tempfile.NamedTemporaryFile("w",suffix=".json",delete=False) as h: h.write(json.dumps(a,ensure_ascii=False))
    E=Engine(h.name,json.dumps(b)); os.unlink(h.name); ix={c:i for i,c in enumerate(E.ids())}; S=[];O=[]; us=[]
    for t,(L,f) in pools.items():
        X=np.full((len(L),7,2),-1,np.int32)
        for i,l in enumerate(L):
            for j,(u,e) in enumerate(l): X[i,j]=ix[u],ix.get(e,-1)
        M=np.asarray(E.cross(X,X),float); M=(M+1-M.T)/2; x=solve(M)
        S.append(np.bincount(f,x,len(A.FINE)))
        us.append([sum(w for w,l in zip(x,L) if any(c in(base(u),base(e) if e else "") for u,e in l)) for c in("petrifying_eye","medusa","general")])
    R=np.mean(S,0); late=np.mean(S[1:],0); u=np.mean(us[1:],0)
    print(f"{k:　<16}"," ".join(f"{A.FINE[i]}{R[i]:.0%}" for i in(0,1,2,4,5,6,7)),f"| {A.spread(list(R)):.1f}路 各档{np.mean([A.spread(list(s)) for s in S]):.1f} | 50档起 眼{u[0]:.0%} 美{u[1]:.0%} 将{u[2]:.0%}",flush=True)
