import json
import numpy as np
from collections import Counter,defaultdict
from pathlib import Path
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]; has=lambda l:{base(c) for u in l for c in u if c}
T=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(('kS','kSr')) for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]
print('— 实战（骑士王前四位的 600 局）')
for lab in S.STAGES:
    s=S.classify([r for r in T if r['turn'] in S.STAGES[lab]],ab,np.random.default_rng(3)); w=defaultdict(list); vs=defaultdict(list); g=[r for r in s if tm(r)=='战前']
    for a,b,p in AS.fights(s,S.STAGES[lab]):
        if .9<a['value']/max(b['value'],1)<1.1:
            for x,y,z in((a,b,p),(b,a,1-p)):
                if tm(x)=='战前' and tm(y)!='战前': w[x['gain'][0]].append(z); vs[y['gain'][0]].append(z)
    al=Counter(r['time'][1] and ('战前' in r['time']) for r in s)
    print(lab,f"战前为主{len(g)/len(s):.1%}，混合里战前占一半的{al[True]/len(s):.0%}",'变种',' '.join(f"{k}{v/len(g):.0%}(胜{np.mean(w[k]) if w[k] else float('nan'):.0%},{len(w[k])})" for k,v in Counter(r['gain'][0] for r in g).most_common(6)),'| 打对面主收益',' '.join(f"{k}{np.mean(v):.0%}({len(v)})" for k,v in vs.items() if len(v)>=20))
print('— 均衡（协战减半，原卡牌）')
for t in('5-4-33','6-4-44','6-5-50','7-5-66','7-5-85'):
    s=json.loads(Path(f'/tmp/bot-lab/assist/tiers_new/{t}.json').read_text()); L=[([[u,e or ''] for u,e in s['pool'][i]],w) for i,w in s['mix']]; L=[x for x in L if ab.known(x[0])]; rows=S.classify([{'lineup':l,'w':w} for l,w in L],ab,np.random.default_rng(3)); W=sum(r['w'] for r in rows); g=[r for r in rows if tm(r)=='战前']; G=sum(r['w'] for r in g)
    C=Counter(); [C.update({r['gain'][0]:r['w']}) for r in g]; print(t,f"战前{G/W:.0%}",' '.join(f"{k}{v/G:.0%}" for k,v in C.most_common(5)))
    for k,v in C.most_common(3):
        h=[r for r in g if r['gain'][0]==k]; Z=Counter(); [Z.update({c:r['w'] for c in has(r['lineup'])}) for r in h]; b=max(h,key=lambda r:r['w'])
        if v/G>=.08: print(f"    战前{k}：",'、'.join(f"{name(c)}{q/v:.0%}" for c,q in Z.most_common(8)),'| 例',' → '.join(name(u)+('+'+name(e) if e else '') for u,e in b['lineup']))
