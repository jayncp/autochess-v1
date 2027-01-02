import sys,json,copy
import numpy as np
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); CL={'petrifying_eye','medusa'}
def mk(tag,f):
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW)
    for c in a+b:
        if 'clear_skills' in (c.get('special_skills') or {}): f(c,c['special_skills']['clear_skills'],c['id'].endswith('_awakened'))
    p=f'/tmp/bot-lab/v_{tag}.json'; open(p,'w').write(json.dumps(a)); E=Engine(p,json.dumps(b)); return E,{c:i for i,c in enumerate(E.ids())}
def cnt(c,s,w): s['count']-=1
def ent(c,s,w): s['timings']=['on_enter']
def eng(c,s,w): s['timings']=['on_engage']
def both(*f): return lambda c,s,w:[g(c,s,w) for g in f]
def eye(f): return lambda c,s,w: f(c,s,w) if c['id']=='petrifying_eye' else None
V={'现在':lambda *a:None,'都少清一位':cnt,'都只在入场清':ent,'都只在交战清':eng,'只在入场、少一位':both(ent,cnt),'眼只在入场':eye(ent),'眼只入场+美少一位':lambda c,s,w:(ent if c['id']=='petrifying_eye' else cnt)(c,s,w)}
T=[r for run in('nS2tok','nS2r') for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; tm=lambda r:'混合' if r['time'][1] else r['time'][0]
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,e) in enumerate(l): X[i,k]=ix[u],ix.get(e or '',-1)
    return X
S.SAMPLE=6000
for lab in('11–15','16 起'):
    rng=np.random.default_rng(5); s=S.classify([r for r in T if r['turn'] in S.STAGES[lab]],ab,rng); foe=[s[i]['lineup'] for i in rng.choice(len(s),200,replace=False)]
    G={t:[r['lineup'] for r in s if tm(r)==t][:220] for t in('战前','入场','交战','混合')}
    spots={}
    for card in CL:
        k=0 if CARDS[card]['type']=='character' else 1; peers=[c for c,v in CARDS.items() if v['type']==CARDS[card]['type'] and v['star']==5]
        sp=[(r['lineup'],i) for r in s for i,u in enumerate(r['lineup']) if base(u[k]) in peers and not u[0].endswith('_awakened')]; spots[card]=(k,peers,[sp[i] for i in rng.choice(len(sp),90,replace=False)])
    print('##',lab)
    for tag,f in V.items():
        E,ix=mk('x',f); F=enc(ix,foe); o=[f"{t}{np.asarray(E.cross(enc(ix,l),F)).mean():.0%}" for t,l in G.items()]; z=[]
        for card,(k,peers,sp) in spots.items():
            m=[]
            for c in peers:
                L=[]
                for l,i in sp:
                    n=[list(u) for u in l]; n[i][k]=c
                    if k==0: u=n.pop(i); L+=[[*n[:j],u,*n[j:]] for j in(0,1,3,len(n))]
                    else: L+=[[[u[0],(c if j==h else (l[h][1] if j==i else u[1]))] for j,u in enumerate(l)] for h in (0,1,min(3,len(l)-1),len(l)-1)]
                v=np.asarray(E.cross(enc(ix,L),F[:100])).mean(1).reshape(-1,4).max(1); m.append(v.mean())
            m=np.array(m); j=peers.index(card); z.append(f"{name(card)}第{(m>m[j]).sum()+1}/{len(m)}（{m[j]-np.median(m):+.0%}）")
        print(f"  {tag:　<10}",' '.join(o),'|',' '.join(z))
