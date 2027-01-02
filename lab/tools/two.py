"""两维分类的雏形：时机（战前/入场/交战，按星级加权，过半算专、不过半算混）× 主要收益（最多的一项；第二项有它七成算双修）"""
import sys,json
from collections import Counter,defaultdict
import numpy as np
from autochess_tools.bots import assist as A
from autochess_tools.bots.estimate import combine
from autochess_tools.bots.report import base,load,CARDS
TM={"pre_battle":"战前","on_enter":"入场","on_engage":"交战"}; SK={"rage":"狂暴","rally":"集结","support":"支援","inspire":"振奋","corrode":"腐蚀"}
def star(c): return CARDS[base(c)]["star"]*(3 if c.endswith("_awakened") else 1) if c else 0
def kind(l):
    t=Counter(); s=Counter()
    for u,e in l:
        c=combine(u,e); w=star(u)+star(e); ts=[TM[x] for x in c["timings"]]; sp=c["special"]
        if c["skills"] or sp:
            for x in ts: t[x]+=w/len(ts)
        hit=[SK[k] for k in c["skills"] if k in SK]
        for k,p in sp.items():
            q=p.get("skill") if isinstance(p,dict) else None
            if q in SK: hit.append(SK[q])
            elif k in("shelter","sturdy","bless","immune_lethal","halve_pre_battle_damage","halve_noncombat_damage"): hit.append("防守")
            elif k in("lethal","execute"): hit.append("致命")
            elif k=="on_timing_gain_all": hit.append("振奋")
        for x in hit: s[x]+=w/len(hit)
    T=max(t,key=t.get) if t else "无"; T=T if t and t[T]>sum(t.values())/2 else "混合"
    o=s.most_common(2)
    return T,(o[0][0] if o else "无"),(len(o)>1 and o[1][1]>=.7*o[0][1]),(o[1][0] if len(o)>1 else "")
W={"win":1,"loss":0,"draw":.5}
for run in sys.argv[1:]:
    R=[r for r in load(run) if r["t"]=="turn" and r["lineup"] and all(c=="" or base(c) in CARDS for u in r["lineup"] for c in u)]
    for r in R: r["k"]=kind(r["lineup"])
    print("##",run)
    for lo,hi in((6,10),(11,15),(16,99)):
        S=[r for r in R if lo<=r["turn"]<=hi]; n=len(S); f=lambda C:" ".join(f"{k}{v/n:.0%}" for k,v in C.most_common(7))
        P=Counter(r["k"][0]+r["k"][1] for r in S); p=np.array(list(P.values()))/n
        print(f" {lo}–{hi} 时机 {f(Counter(r['k'][0] for r in S))} | 收益 {f(Counter(r['k'][1] for r in S))} | 双修{np.mean([r['k'][2] for r in S]):.0%} | 约{np.exp(-(p*np.log(p)).sum()):.1f}种")
        print("    ","、".join(f"{k}{v/n:.0%}(胜{np.mean([W[r['result']] for r in S if r['k'][0]+r['k'][1]==k]):.0%})" for k,v in P.most_common(10)))
    F=defaultdict(list)
    for a,b,p in A.fights([dict(r,route=0) for r in R],range(14,99)):
        if .9<a["value"]/max(b["value"],1)<1.1:
            F[a["k"][0],b["k"][0]].append(p); F[b["k"][0],a["k"][0]].append(1-p)
    print("  14回合起时机互打"," ".join(f"{a}打{b}{np.mean(F[a,b]):.0%}({len(F[a,b])})" for a,b in(("战前","入场"),("入场","交战"),("交战","战前"),("混合","入场"),("混合","交战"),("混合","战前")) if F[a,b]))
