import json,copy
import numpy as np
from collections import defaultdict
from pathlib import Path
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load,base
from autochess_tools.data import REPO
from autochess_engine import Engine
exec(open('/tmp/bot-lab/ral.py').read().split("V={'现在'")[0].split("def rl(")[0].split("RAW,AW=")[0]); RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.PANEL=100; G=len(S.GAINS); TN=list(S.TIMES); GN=list(S.GAINS); GROW=('狂暴','集结','支援','振奋','腐蚀'); gi=[GN.index(g) for g in GROW]; fi=[i for i in range(G) if i not in gi]
def kind(r):
    v=np.maximum(r['drop'],0); g,t=v[:G],v[G:]
    if g[fi].max()>g[gi].max(): return '靠功能'
    o=np.argsort(-t); m=GN[gi[int(np.argmax(g[gi]))]]
    return '双时机' if t[o[1]]>=.7*t[o[0]] else TN[o[0]]+m
T0=[dict(r,seed=r['seed']+10**7*i,route=0) for i,run in enumerate(('hS','hSr','hS2')) for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]
st=lambda l:'觉醒' if any(u=='chanter_awakened' for u,_ in l) else '普通' if any(u=='chanter' for u,_ in l) else '没有'
def ed(ins=None,n=None,w=None):
    def f(c):
        if base(c['id'])!='chanter': return
        aw='awak' in c['id']
        if ins is not None:
            if ins: c['skills_1']['inspire']=ins
            else: c.pop('skills_1')
        v=w if aw else n
        if v is not None:
            if v: c['special_skills']['grant']['amount']=v
            else: c.pop('special_skills')
    return f
V={'现在':ed(),'振奋去掉':ed(ins=0),'振奋1':ed(ins=1),'给集结去掉':ed(n=0,w=0),'只觉醒4→3':ed(w=3),'只觉醒4→2':ed(w=2),'普通1觉醒2':ed(n=1,w=2),'普通1觉醒3':ed(n=1,w=3)}
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
D={}
for lab,(a,b) in {'11–15':(11,15),'16起':(16,99)}.items():
    T=[r for r in T0 if a<=r['turn']<=b]; c={k:np.mean([st(r['lineup'])==k for r in T]) for k in('普通','觉醒')}; w=defaultdict(list)
    for x0,y0,p in AS.fights(T,range(a,b+1)):
        if .9<x0['value']/max(y0['value'],1)<1.1:
            for x,y,z in((x0,y0,p),(y0,x0,1-p)):
                i,j=st(x['lineup']),st(y['lineup'])
                if i!=j and j=='没有': w[i].append(z)
    S.SAMPLE=5000; s=S.classify(T,ab,np.random.default_rng(2)); k=np.array([kind(r) for r in s]); L=[r['lineup'] for r in s]; e=[l for l,q in zip(L,k) if q=='入场集结']; D[lab]=(L,k,np.array([st(l) for l in L]))
    print('##',lab,f"全体：普通{c['普通']:.1%} 觉醒{c['觉醒']:.1%}；入场集结里 普通{np.mean([st(l)=='普通' for l in e]):.0%} 觉醒{np.mean([st(l)=='觉醒' for l in e]):.0%}；实战同价值打没有的 普通{np.mean(w['普通']):.0%}({len(w['普通'])}) 觉醒{np.mean(w['觉醒']):.0%}({len(w['觉醒'])})")
for tag,f in V.items():
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW); [f(c) for c in a+b]; Path('/tmp/bot-lab/v_h.json').write_text(json.dumps(a)); E=Engine('/tmp/bot-lab/v_h.json',json.dumps(b)); ix={c:i for i,c in enumerate(E.ids())}; o=[]
    for lab,(L,k,q) in D.items(): X=enc(ix,L); m=np.asarray(E.cross(X,X[:450])).mean(1); en=np.array([z.startswith('交战') for z in k]); o.append(f"{lab} 入场集结{m[k=='入场集结'].mean():.1%} 入场振奋{m[k=='入场振奋'].mean():.1%} 交战{m[en].mean():.1%} 带普通的{m[q=='普通'].mean():.1%} 带觉醒的{m[q=='觉醒'].mean():.1%}")
    print(f"{tag:　<8}",' | '.join(o),flush=True)
