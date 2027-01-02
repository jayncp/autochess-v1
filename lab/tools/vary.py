"""同一桌、不同局之间的花样：同桌几种打法、两家阵容像不像、单张最高、每种路线占多少。参数：全桌的明细"""
import sys
import numpy as np
from collections import Counter,defaultdict
from itertools import combinations
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base
from autochess_tools.data import name
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=40; G=len(S.GAINS)
for run in sys.argv[1:]:
    R=[r for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; end=[r for r in load(run) if r['t']=='end']; print('##',run,'步数中位',int(np.median([sum(r['ops'].values()) for r in R])))
    for lab,t in(('第 9 回合',9),('第 14 回合',14)):
        rows=[r for r in R if r['turn']==t]; s=S.classify(rows,ab,np.random.default_rng(1)); g=defaultdict(list)
        for r in s: d=r['drop']; r['k']=S.label(d[G:],tuple(S.TIMES))[0]+S.label(d[:G],S.GAINS)[0]; r['h']={base(c) for u in r['lineup'] for c in u if c}; g[r['seed'],r['swap']].append(r)
        full=[v for v in g.values() if len(v)>=5]; C=Counter(r['k'] for r in s); n=len(s); H=Counter(c for r in s for c in r['h'])
        sim=[len(a['h']&b['h'])/len(a['h']|b['h']) for v in full for a,b in combinations(v,2)]; q=np.random.default_rng(0); cross=[len(a['h']&b['h'])/len(a['h']|b['h']) for a,b in zip(q.choice(s,3000),q.choice(s,3000)) if a['seed']!=b['seed']]
        print(f" {lab} 同桌{np.mean([len(v) for v in full]):.1f}家有{np.mean([len({r['k'] for r in v}) for v in full]):.1f}种打法，同一种最多几家{np.mean([max(Counter(r['k'] for r in v).values()) for v in full]):.1f} | 两家相同的牌 同桌{np.mean(sim):.0%} 隔局{np.mean(cross):.0%} | 全部约{S.spread(C):.1f}种 | 单张最高 "+'、'.join(f'{name(c)}{v/n:.0%}' for c,v in H.most_common(3))+" | "+' '.join(f'{k}{v/n:.0%}' for k,v in C.most_common(8)))
