import sys
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load,base
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=50; tm=lambda r:'混合' if r['time'][1] else r['time'][0]; TT=('战前','入场','交战','混合'); G=len(S.GAINS)
R=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(sys.argv[1:]) for r in load(run)]; rank={(r['seed'],r['swap'],r['seat']):r['rank'] for r in R if r['t']=='end'}; T=[r for r in R if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; key=lambda r:(r['seed'],r['swap'],r['seat'])
bands=[(4,6),(7,9),(10,12),(13,15),(16,18),(19,30)]; w={}; occ={}; lab=defaultdict(dict)
for b in bands:
    s=S.classify([r for r in T if b[0]<=r['turn']<=b[1]],ab,np.random.default_rng(3)); d=defaultdict(list); occ[b]=Counter(tm(r) for r in s)
    for r in s: d[tm(r)].append({'win':1,'loss':0,'draw':.5}[r['result']]); lab[key(r)][r['turn']]=tm(r)
    w[b]={t:(np.mean(d[t]),len(d[t])) for t in TT}
print('回合段   '+' '.join(f"{a}–{b}" for a,b in bands))
for t in TT: print(t,'占',' '.join(f"{occ[b][t]/sum(occ[b].values()):.0%}" for b in bands),'| 胜率（不控价值）',' '.join(f"{w[b][t][0]:.0%}" for b in bands))
for nm,lo,hi in(('中期走（7–12 回合里最多的）',7,12),('后期走（13 回合起最多的）',13,99)):
    g=defaultdict(list); z={}
    for k,v in lab.items():
        c=Counter(x for t,x in v.items() if lo<=t<=hi)
        if c: z[k]=c.most_common(1)[0][0]; g[z[k]].append(rank[k])
    print(nm,' '.join(f"{t} {len(g[t])}人 平均{np.mean(g[t]):.2f} 前四{np.mean(np.array(g[t])<=4):.0%} 第一{np.mean(np.array(g[t])==1):.1%}±{(np.mean(np.array(g[t])==1)*(1-np.mean(np.array(g[t])==1))/len(g[t]))**.5:.1%} 第一÷前四{np.mean(np.array(g[t])==1)/np.mean(np.array(g[t])<=4):.0%}" for t in TT))
L={}
for r in T: L.setdefault(key(r),{})[r['turn']]=r['life']
tw=[r for r in T if r['turn']>=12 and any(base(a[0])=='phoenix' and base(b[0])=='phoenix' for a,b in zip(r['lineup'],r['lineup'][1:]))]
print('凤凰塔（两个玄凤相邻）',len(tw),'套次，',len({key(r) for r in tw}),'人；一共',len(rank),'人。胜率',np.mean([{'win':1,'loss':0,'draw':.5}[r['result']] for r in tw]) if tw else None,'；场上有两个玄凤的',sum(sum(base(u)=='phoenix' for u,_ in r['lineup'])>1 for r in T))
