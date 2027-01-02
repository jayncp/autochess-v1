import sys
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=50; N=list(S.TIMES); G=len(S.GAINS); tot={}
for run in sys.argv[1:]:
    R=load(run); rank={(r['seed'],r['swap'],r['seat']):r['rank'] for r in R if r['t']=='end'}; T=[r for r in R if r['t']=='turn' and r['turn']>=13 and r['lineup'] and ab.known(r['lineup'])]; A1=defaultdict(Counter);A2=defaultdict(Counter)
    for b in((13,15),(16,18),(19,30)):
        for r in S.classify([r for r in T if b[0]<=r['turn']<=b[1]],ab,np.random.default_rng(3)):
            k=(r['seed'],r['swap'],r['seat']); A1[k]['混合' if r['time'][1] else r['time'][0]]+=1; A2[k][N[int(np.argmax(r['drop'][G:G+3]))]]+=1
    for nm,A in(('有混合',A1),('无混合',A2)):
        g=defaultdict(list); [g[c.most_common(1)[0][0]].append((k[0],rank[k])) for k,c in A.items()]
        print(run,nm,' '.join(f"{t} {len(g[t])}人 {np.mean([x for _,x in g[t]]):.2f} 第一{np.mean([x==1 for _,x in g[t]]):.1%}" for t in('战前','入场','交战','混合') if g[t])); tot[run,nm]=g
def boot(a,b,nm,t,rng=np.random.default_rng(0)):
    def col(rs): 
        d=defaultdict(list)
        for r in rs:
            for s,x in tot[r,nm][t]: d[r,s].append(x)
        v=list(d.values()); return np.array([sum(x) for x in v]),np.array([len(x) for x in v]),np.array([sum(y==1 for y in x) for x in v])
    (s1,n1,w1),(s2,n2,w2)=col(a),col(b); i=rng.integers(0,len(n1),(3000,len(n1))); j=rng.integers(0,len(n2),(3000,len(n2)))
    d=s2[j].sum(1)/n2[j].sum(1)-s1[i].sum(1)/n1[i].sum(1); w=w2[j].sum(1)/n2[j].sum(1)-w1[i].sum(1)/n1[i].sum(1)
    return f"{t} {s1.sum()/n1.sum():.2f}→{s2.sum()/n2.sum():.2f} 差{s2.sum()/n2.sum()-s1.sum()/n1.sum():+.2f}[{np.percentile(d,2.5):+.2f},{np.percentile(d,97.5):+.2f}] 第一差{np.mean(w):+.1%}[{np.percentile(w,2.5):+.1%},{np.percentile(w,97.5):+.1%}] 人数{n1.sum()}→{n2.sum()}"
if 'gS' in sys.argv:
    for nm in('有混合','无混合'): print('合计',nm,'；'.join(boot(['gS','gSr','gS2'],['fS','fSr','fS2'],nm,t) for t in('战前','入场','交战','混合') if tot['gS',nm][t]))
