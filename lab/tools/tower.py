import json,copy,sys
import numpy as np
from collections import Counter
from pathlib import Path
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
BUD=int(sys.argv[1]); SEED=int(sys.argv[2]); RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened'))
def mk(b):
    a,w=copy.deepcopy(RAW),copy.deepcopy(AW)
    for c in a+w:
        if c['id'].startswith('phoenix'): c['special_skills']['bless']['amount']=b*(2 if 'awak' in c['id'] else 1) if b>1 else c['special_skills']['bless']['amount']
    p=f'/tmp/bot-lab/v_t{b}_{BUD}_{SEED}.json'; Path(p).write_text(json.dumps(a)); E=Engine(p,json.dumps(w)); return E,{c:i for i,c in enumerate(E.ids())}
E1=mk(1); E2=mk(2)
star=lambda c:CARDS[base(c)]['star'] if c else 0; val=lambda l:sum(star(u)*(3 if u.endswith('_awakened') else 1)+star(e) for u,e in l)
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
ok=lambda l:all(not c or c in E1[1] for u in l for c in u)
T=[r['lineup'] for run in('lS','lSr') for r in load(run) if r['t']=='turn' and r['lineup'] and r['turn']>=13 and ok(r['lineup']) and all(base(c) in CARDS for u in r['lineup'] for c in u if c)]; T=[l for l in T if abs(val(l)/BUD-1)<.09]
rng=np.random.default_rng(SEED); ii=rng.permutation(len(T)); foe=[T[i] for i in ii[:160]]; test=[T[i] for i in ii[160:460]]; start=[T[i] for i in ii[460:700] if len(T[i])==7]
U=[c for c,v in CARDS.items() if v['type']=='character' and v['star']>=3]; U+=[c['id'] for c in AW if base(c['id']) in U and c['star']<=4]; Q=[c for c,v in CARDS.items() if v['type']=='equipment' and v['star']>=2]
def legal(l,tower):
    if not BUD*.93<=val(l)<=BUD*1.03: return False
    c=Counter(base(x) for u in l for x in u if x)
    if any(v>2 for k,v in c.items() if CARDS[k]['star']>=4): return False
    if tower: return any(l[i][0]=='phoenix' and l[i+1][0]=='phoenix' for i in range(len(l)-2))
    return True
def mutate(l):
    m=[list(u) for u in l]
    for _ in range(rng.integers(1,4)):
        k=rng.integers(5); i,j=rng.integers(7,size=2)
        if k<=1: m[i][0]=U[rng.integers(len(U))]
        elif k==2: m[i][1]=Q[rng.integers(len(Q))]
        elif k==3: m.insert(j,m.pop(i))
        else: m[i][1],m[j][1]=m[j][1],m[i][1]
    return m
def climb(E,ix,F,tower,n=70,w=120):
    l=copy.deepcopy(start[rng.integers(len(start))])
    if tower:
        at=rng.integers(1,4); l[at][0]=l[at+1][0]='phoenix'
        for _ in range(3000):
            if legal(l,True): break
            i=rng.integers(7); q=rng.integers(2); m=copy.deepcopy(l)
            if q==0 and i not in(at,at+1): m[i][0]=U[rng.integers(len(U))]
            elif q: m[i][1]=Q[rng.integers(len(Q))]
            if abs(val(m)-BUD)<=abs(val(l)-BUD) or rng.random()<.1: l=m
        else: return None
    best=-1.
    for _ in range(n):
        C=[m for m in(mutate(l) for _ in range(w)) if legal(m,tower)]
        if not C: continue
        v=np.asarray(E.cross(enc(ix,C),F)).mean(1); j=int(v.argmax())
        if v[j]>best: best,l=v[j],C[j]
    return l
for tag,(E,ix),tower in(('凤凰塔',E1,True),('不限打法',E1,False),('凤凰塔，玄凤神佑2',E2,True)):
    F=enc(ix,foe); O=[x for x in(climb(E,ix,F,tower) for _ in range(5)) if x]; v=np.asarray(E.cross(enc(ix,O),enc(ix,test))).mean(1); o=np.argsort(-v)
    print(f"价值{BUD} {tag}：没见过的 {len(test)} 套人机阵容上胜率 最好{v[o[0]]:.0%} 平均{v.mean():.0%}"); print('   ',' → '.join(name(base(u))+('*' if 'awak' in u else '')+('+'+name(e) if e else '') for u,e in O[o[0]]),flush=True)
    if tag=='凤凰塔': tw=O
    if tag=='不限打法': print('    塔打不限打法的',f"{np.asarray(E.cross(enc(ix,tw),enc(ix,O))).mean():.0%}")
