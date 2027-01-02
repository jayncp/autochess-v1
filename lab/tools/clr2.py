import json,copy
import numpy as np
from pathlib import Path
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.PANEL=100; N=list(S.TIMES); G=len(S.GAINS)
def ed(**k):
    def f(c):
        if c['id'] in k: k[c['id']](c['special_skills']['clear_skills'],c)
    return f
ent=lambda s,c:s.__setitem__('timings',['on_enter'])
def cnt(n): return lambda s,c:s.__setitem__('count',n)
def rg(n): return lambda s,c:(ent(s,c),c['skills_1'].__setitem__('rage',n))
V={'现在：清两位，入场+交战':None,'工作区那版：清一位（觉醒两位）':ed(medusa=cnt(1),petrifying_eye=cnt(1),medusa_awakened=cnt(2)),'你的改法：入场清两位，觉醒入场+交战清三位':ed(medusa=ent,petrifying_eye=ent),'只改石化之眼':ed(petrifying_eye=ent),'你的改法+美杜莎狂暴4→8':ed(medusa=rg(8),petrifying_eye=ent)}
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
D={}
for lab,(a,b) in {'11–15':(11,15),'16起':(16,99)}.items():
    T=[r for run in('fS','fSr','fS2') for r in load(run) if r['t']=='turn' and r['lineup'] and a<=r['turn']<=b and ab.known(r['lineup'])]; S.SAMPLE=3000; s=S.classify(T,ab,np.random.default_rng(2)); D[lab]=([r['lineup'] for r in s],np.array([N[int(np.argmax(r['drop'][G:G+3]))] for r in s]))
def ranks(E,ix,cards,lab,only,seed=3):
    L,ty=D[lab]; q=np.random.default_rng(seed); foe=enc(ix,[L[i] for i in q.choice(len(L),150,replace=False)]); out={}
    for kd,st in {(0 if CARDS[c]['type']=='character' else 1,CARDS[c]['star']) for c in cards}:
        peers=[c for c,v in CARDS.items() if (v['type']=='character')==(kd==0) and v['star']==st]; sp=[(l,i) for l,t in zip(L,ty) if only is None or t==only for i,u in enumerate(l) if u[kd] in peers and not u[0].endswith('_awakened')]; sp=[sp[i] for i in q.choice(len(sp),min(90,len(sp)),replace=False)]; val={}
        for c in peers:
            Y=[];cut=[0]
            for l,i in sp:
                for j in range(len(l)):
                    n=[list(u) for u in l]
                    if kd==0: u=n.pop(i); u[0]=c; n.insert(j,u)
                    else: n[i][1]=n[j][1]; n[j][1]=c
                    Y.append(n)
                cut.append(len(Y))
            v=np.asarray(E.cross(enc(ix,Y),foe)).mean(1); val[c]=np.mean([v[m:z].max() for m,z in zip(cut,cut[1:])])
        med=np.median(list(val.values())); [out.__setitem__(c,(1+sum(x>val[c] for x in val.values()),len(val),val[c]-med)) for c in cards if c in val]
    return out
for tag,f in V.items():
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW)
    if f: [f(c) for c in a+b]
    Path('/tmp/bot-lab/v_c.json').write_text(json.dumps(a)); E=Engine('/tmp/bot-lab/v_c.json',json.dumps(b)); ix={c:i for i,c in enumerate(E.ids())}; print('##',tag)
    for lab,(L,ty) in D.items():
        X=enc(ix,L); m=np.asarray(E.cross(X,X[:400])); r=ranks(E,ix,['medusa','petrifying_eye'],lab,None); print('  ',lab,' '.join(f"{t}{m[ty==t].mean():.1%}" for t in N),f"交战打入场{m[np.ix_(ty=='交战',ty[:400]=='入场')].mean():.1%} |",' '.join(f"{name(c)}第{v[0]}/{v[1]}({v[2]:+.1%})" for c,v in r.items()),flush=True)
E0=Engine(str(REPO/'data/cards.json'),json.dumps(AW)); ix={c:i for i,c in enumerate(E0.ids())}
eng=[c for c,v in CARDS.items() if v['star']>=4 and ('on_engage' in (v.get('timing_1') or []) or 'on_engage' in (v.get('timing_2') or []) or 'on_engage' in json.dumps(v.get('special_skills') or {}) or 'rage' in json.dumps(v))]
al={lab:ranks(E0,ix,eng,lab,'交战') for lab in D}; T={lab:[{base(c) for u in l for c in u if c} for l in D[lab][0]] for lab in D}
print('## 4、5 星交战牌：换进交战阵容排第几 | 全体出场')
for c in sorted(eng,key=lambda c:(CARDS[c]['type'],CARDS[c]['star'],al['11–15'][c][0])): print(f"{CARDS[c]['star']}★{'装备' if CARDS[c]['type']!='character' else ''}{name(c)}",' '.join(f"{lab} 第{al[lab][c][0]}/{al[lab][c][1]}({al[lab][c][2]:+.1%}) 出场{np.mean([c in h for h in T[lab]]):.0%}" for lab in D))
