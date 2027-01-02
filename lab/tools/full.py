import sys
from collections import Counter
import numpy as np
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import base,load,strikers
from autochess_tools.data import name
for run in sys.argv[1:]:
    R=load(run); T=[r for r in R if r["t"]=="turn" and r["lineup"] and r["turn"]>=6]
    for r in T: r["route"]=A.route(r); r["f"]=A.FINE[A.fine(r)]; r["s"]={base(c) for u in r["lineup"] for c in u if c}
    G={}
    for r in T: G[r["seed"],r["swap"],r["seat"]]=r if (k:=G.get((r["seed"],r["swap"],r["seat"]))) is None or k["turn"]<r["turn"] else k
    rank={(r["seed"],r["swap"],r["seat"]):r["rank"] for r in R if r["t"]=="end"}
    print("##",run,"一局",f"{np.mean([max(r['turn'] for r in v) for v in [[r] for r in G.values() if 1]]):.1f}")
    for lab,S in(("11–15",[r for r in T if 11<=r["turn"]<=15]),("16起",[r for r in T if r["turn"]>=16]),("前四",[r for k,r in G.items() if rank.get(k,9)<=4]),("第一",[r for k,r in G.items() if rank.get(k)==1])):
        f=Counter(r["f"] for r in S); n=len(S); k=np.array([len(strikers(r)) for r in S]); C=Counter(c for r in S for c in r["s"])
        print(f" {lab:5}"," ".join(f"{g}{f[g]/n:.0%}" for g in A.FINE if f[g]/n>.005),f"约{A.spread([v/n for v in f.values()]):.1f}路 | 协战0/1/2+ {np.mean(k==0):.0%}/{np.mean(k==1):.0%}/{np.mean(k>=2):.0%} | "+"、".join(f"{name(c)}{v/n:.0%}" for c,v in C.most_common(7)),"| 忍"+f"{C['ninja']/n:.0%} 苦{C['kunai']/n:.0%} 幻{C['phantom_blade']/n:.0%} 眼{C['petrifying_eye']/n:.0%} 美{C['medusa']/n:.0%} 将{C['general']/n:.0%} 令{C['general_token']/n:.0%}")
