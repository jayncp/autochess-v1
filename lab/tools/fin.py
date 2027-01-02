import sys
import numpy as np
from collections import defaultdict
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=100; G=len(S.GAINS); TN=list(S.TIMES); GN=list(S.GAINS)
R=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(sys.argv[1:]) for r in load(run)]; rank={(r['seed'],r['swap'],r['seat']):r['rank'] for r in R if r['t']=='end'}; T=[r for r in R if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; key=lambda r:(r['seed'],r['swap'],r['seat']); rng=np.random.default_rng(0)
def table(title,groups,n0):
    print('##',title,'一共',n0,'人')
    seeds=sorted({k[0] for g in groups.values() for k in g}); at={s:i for i,s in enumerate(seeds)}; D=rng.integers(0,len(seeds),(2000,len(seeds)))
    for t,ks in sorted(groups.items(),key=lambda kv:np.mean([rank[k] for k in kv[1]])):
        if len(ks)<.03*n0: continue
        M=np.zeros((4,len(seeds)))
        for k in ks: x=rank[k]; M[:,at[k[0]]]+=[1,x,x<=4,x==1]
        b=M[:,D].sum(2); q=lambda i:1.96*np.std(b[i]/b[0]); m=M.sum(1)
        print(f"{t} 占{len(ks)/n0:.0%} 名次{m[1]/m[0]:.2f}±{q(1):.2f} 前四{m[2]/m[0]:.0%}±{q(2):.0%} 第一{m[3]/m[0]:.1%}±{q(3):.1%} 垫底两名{np.mean([rank[k]>=7 for k in ks]):.0%}")
for title,lo,hi,bands in(('后期 13 回合起',13,99,((13,15),(16,18),(19,30))),('中期 7–12 回合',7,12,((7,9),(10,12)))):
    acc=defaultdict(lambda:np.zeros(G+3)); rows=[]
    for b in bands:
        s=S.classify([r for r in T if b[0]<=r['turn']<=b[1]],ab,np.random.default_rng(7)); rows+=s
        for r in s: acc[key(r)]+=np.maximum(r['drop'],0)
    t={k:TN[int(v[G:].argmax())] for k,v in acc.items()}; g={k:GN[int(v[:G].argmax())] for k,v in acc.items()}
    for nm,f in(('按时机',t),('按收益',g),('时机×收益',{k:t[k]+g[k] for k in t})):
        d=defaultdict(list); [d[v].append(k) for k,v in f.items()]; table(title+' '+nm,d,len(acc))
