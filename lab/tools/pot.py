import json
import numpy as np
from collections import Counter
from pathlib import Path
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]
T=[r for run in('nS2tok','nS2r') for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup']) and r['turn']>=11]
def val(l): return sum(CARDS[base(u)]['star']*(3 if u.endswith('_awakened') else 1)+(CARDS[base(e)]['star'] if e else 0) for u,e in l)
for t in('6-5-50','7-5-66','7-5-85'):
    s=json.loads(Path(f'/tmp/bot-lab/assist/tiers_new/{t}.json').read_text()); w=dict(s['mix']); idx=list(w); L=[[[u,e or ''] for u,e in s['pool'][i]] for i in idx]; W=np.array([w[i] for i in idx]); keep=[i for i,l in enumerate(L) if ab.known(l)]; L=[L[i] for i in keep]; W=W[keep]/W[keep].sum()
    med=np.median([val(l) for l in L]); foe=[r['lineup'] for r in T if abs(val(r['lineup'])/med-1)<.08]; rng=np.random.default_rng(1); foe=[foe[i] for i in rng.choice(len(foe),min(250,len(foe)),replace=False)]
    rows=[{'lineup':l,'i':i} for i,l in enumerate(L)]; F=ab.encode(foe); wr=np.asarray(ab.engine.cross(ab.encode(L),F)).mean(1); S.PANEL=60
    rr=S.classify(rows,ab,np.random.default_rng(3)); ty={r['i']:tm(r) for r in rr}; bt=S.classify([{'lineup':l} for l in foe],ab,np.random.default_rng(3)); be={q:np.asarray(ab.engine.cross(ab.encode([r['lineup'] for r in bt if tm(r)==q]),F)).mean() for q in('战前','入场','交战','混合') if any(tm(r)==q for r in bt)}
    out=[]
    for q in('战前','入场','交战','混合'):
        k=[i for i in range(len(L)) if ty[i]==q]
        if k: out.append(f"{q} 占{W[k].sum():.0%} 打人机{np.average(wr[k],weights=W[k]):.0%}（人机自己的{be.get(q,float('nan')):.0%}）")
    M=np.asarray(ab.engine.cross(ab.encode(L),ab.encode(L))); k=[i for i in range(len(L)) if ty[i]=='交战']; vs=[]
    for q in('战前','入场','混合'):
        j=[i for i in range(len(L)) if ty[i]==q]
        if k and j: vs.append(f"打{q}{(W[k]/W[k].sum())@M[np.ix_(k,j)]@(W[j]/W[j].sum()):.0%}")
    C=Counter(); [C.update({c:W[i] for c in {base(c) for u in L[i] for c in u if c}}) for i in k]; tot=W[k].sum()
    print('##',t,'价值',med,'对手',len(foe),' | '.join(out)); print('   均衡里的交战',' '.join(vs),'常用','、'.join(f"{name(c)}{v/tot:.0%}" for c,v in C.most_common(10)))
    if k: b=max(k,key=lambda i:W[i]); print('   例',' → '.join(name(u)+('+'+name(e) if e else '') for u,e in L[b]),f"打人机{wr[b]:.0%}")
