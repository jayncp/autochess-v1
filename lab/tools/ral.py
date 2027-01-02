import json,copy
import numpy as np
from collections import Counter
from pathlib import Path
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.PANEL=100; G=len(S.GAINS); TN=list(S.TIMES); GN=list(S.GAINS); GROW=('狂暴','集结','支援','振奋','腐蚀'); gi=[GN.index(g) for g in GROW]; fi=[i for i in range(G) if i not in gi]
def kind(r):
    v=np.maximum(r['drop'],0); g,t=v[:G],v[G:]
    if g[fi].max()>g[gi].max(): return '靠功能'
    o=np.argsort(-t); m=GN[gi[int(np.argmax(g[gi]))]]
    return '双时机' if t[o[1]]>=.7*t[o[0]] else TN[o[0]]+m
def rl(i,n,w=None):
    def f(c):
        if base(c['id'])!=i: return
        for k in('skills_1','skills_2'):
            if isinstance(c.get(k),dict) and 'rally' in c[k]: c[k]['rally']=(w if w is not None else 2*n) if c['id'].endswith('_awakened') else n
            if isinstance(c.get(k),dict) and c[k].get('rally')==0: c[k].pop('rally'); 
            if c.get(k)=={}: c.pop(k)
    return f
def gr(n,w): return lambda c: c['special_skills']['grant'].__setitem__('amount',w if 'awak' in c['id'] else n) if base(c['id'])=='chanter' else None
V={'现在':[],'大将军6→5':[rl('general',5,10)],'大将军6→4':[rl('general',4,8)],'将军令牌5→4':[rl('general_token',4)],'冲锋战鼓4→3':[rl('war_drum',3)],'虎符2→1':[rl('tiger_tally',1)],'狮鹫3→2':[rl('griffin_knight',2,4)],'幻灵刀客2→1':[rl('phantom_blade',1,2)],'圣咏者给2→1(觉醒3)':[gr(1,3)],'圣咏者给2→1(觉醒2)':[gr(1,2)],'里拉琴2→1':[rl('lyre',1)],'大将军5+战鼓3':[rl('general',5,10),rl('war_drum',3)],'大将军5+令牌4':[rl('general',5,10),rl('general_token',4)],'大将军5+虎符1':[rl('general',5,10),rl('tiger_tally',1)]}
ids={c['id'] for c in RAW}; lyre=[c['id'] for c in RAW if c['type']=='equipment' and '"rally": 2, "support"' in json.dumps(c)]; V['里拉琴2→1']=[rl(lyre[0],1)] if lyre else []
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
D={}; has=lambda l:{base(c) for u in l for c in u if c}; ral=[c for c,v in CARDS.items() if 'rally' in json.dumps(v)]; KK=('入场集结','交战集结','入场振奋','双时机','靠功能')
for lab,(a,b) in {'11–15':(11,15),'16起':(16,99)}.items():
    T=[r for run in('hS','hSr','hS2') for r in load(run) if r['t']=='turn' and r['lineup'] and a<=r['turn']<=b and ab.known(r['lineup'])]; S.SAMPLE=4000; s=S.classify(T,ab,np.random.default_rng(2)); L=[r['lineup'] for r in s]; k=np.array([kind(r) for r in s]); D[lab]=(L,k); n=len(L); H=[has(l) for l in L]; e=k=='入场集结'
    print('##',lab,'各类',Counter(k).most_common(8)); C=sorted(ral,key=lambda c:-np.mean([c in h for h,q in zip(H,e) if q]))[:13]; print('   带集结的牌 在入场集结/在别的里','、'.join(f"{name(c)}{np.mean([c in h for h,q in zip(H,e) if q]):.0%}/{np.mean([c in h for h,q in zip(H,e) if not q]):.0%}" for c in C))
for tag,fs in V.items():
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW); [f(c) for c in a+b for f in fs]
    Path('/tmp/bot-lab/v_r.json').write_text(json.dumps(a)); E=Engine('/tmp/bot-lab/v_r.json',json.dumps(b)); ix={c:i for i,c in enumerate(E.ids())}; o=[]
    for lab,(L,k) in D.items():
        X=enc(ix,L); m=np.asarray(E.cross(X,X[:450])).mean(1); pre=np.array([q.startswith('战前') for q in k]); en=np.array([q.startswith('交战') for q in k]); o.append(f"{lab} 入场集结{m[k=='入场集结'].mean():.1%} 交战{m[en].mean():.1%}（交战集结{m[k=='交战集结'].mean():.1%}） 战前{m[pre].mean():.1%} 入场振奋{m[k=='入场振奋'].mean():.1%} 双{m[k=='双时机'].mean():.1%}")
    print(f"{tag:　<14}",' | '.join(o),flush=True)
