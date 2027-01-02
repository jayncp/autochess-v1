import numpy as np
from collections import defaultdict
from autochess_tools.bots.report import load
W=[0,1,2,3]
R=load("old_f"); print(set(r["t"] for r in R)); print([ {k:v for k,v in r.items() if k!="lineup"} for r in R if r["t"]!="turn"][:1])
T=[r for r in R if r["t"]=="turn"]; G=defaultdict(list)
for r in T: G[r["seed"],r["swap"],r["seat"]].append(r)
last={k:max(v,key=lambda r:r["turn"]) for k,v in G.items()}
games=defaultdict(list)
for k,r in last.items(): games[k[:2]].append((r["turn"],k))
rank={}
for g,v in games.items():
    for i,(t,k) in enumerate(sorted(v,key=lambda z:(-z[0],-(last[z[1]]["life"])))): rank[k]=i+1
acc=defaultdict(lambda:np.zeros(5)); per=defaultdict(list); L=defaultdict(list); tot=defaultdict(list)
def bd(t): return 0 if t<=5 else 1 if t<=10 else 2 if t<=15 else 3
for k,v in G.items():
    v.sort(key=lambda r:r["turn"]); s=0; z=np.zeros(4)
    for a,b in zip(v,v[1:]+[None]):
        res=a["result"]; s=max(s,0)+1 if res=="win" else min(s,0)-1 if res=="loss" else 0
        if b is not None and b["streak"]!=s and a["turn"]<3: per["mismatch"].append((a["turn"],s,b["streak"]))
        sg=W[min(abs(s),4)-1] if s else 0; w=int(res=="win"); i=min(3,(a["left"]+w+sg)//10)
        if b is not None: per["d"].append(b["gold"]-(a["left"]+w+sg+i+10)); per["dn"].append(a["turn"])
        x=np.array([10,i,w,sg if s>0 else 0,sg if s<0 else 0]); acc[bd(a["turn"])]+=x; per[bd(a["turn"])].append((i,abs(s)>=4, a["left"])); z+=x[1:]
        L["len",bd(a["turn"])].append(min(abs(s),6)*np.sign(s))
    tot[rank[k]].append([*z,len(v),sum(r["earned"] for r in v[-1:])])
print("不符",len(per["mismatch"]))
for b in range(4):
    n=len(per[b]); a=acc[b]/n; print(["1–5","6–10","11–15","16起"][b],"每回合 基础10 利息%.2f 赢%.2f 连胜%.2f 连败%.2f"%tuple(a[1:]),f"满利息{np.mean([i==3 for i,_,_ in per[b]]):.0%} 手里平均{np.mean([g for *_,g in per[b]]):.0f} 4连以上{np.mean([q for _,q,_ in per[b]]):.0%}")
for r in range(1,9):
    m=np.mean(tot[r],0); print("第",r,"名 利息%.0f 赢%.0f 连胜%.1f 连败%.1f 回合%.1f 总金币%.0f"%tuple(m))
# 早期连胜/连败的人最后名次；前7回合
for lab,f in(("前6回合连胜4+",lambda v:max(x["streak"] for x in v if x["turn"]<=7)>=4),("前6回合连败4+",lambda v:min(x["streak"] for x in v if x["turn"]<=7)<=-4)):
    a=[rank[k] for k,v in G.items() if f(v)]; print(lab,len(a),f"{len(a)/len(G):.0%}","平均名次%.2f 前四%.0f%%"%(np.mean(a),100*np.mean(np.array(a)<=4)))

d=np.array(per["d"]); print("核对 下回合的钱-算出来的：相等",f"{np.mean(d==0):.0%}","差的中位",np.median(d[d!=0]), "平均",d.mean())
