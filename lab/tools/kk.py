import json,copy
import numpy as np
from collections import Counter
from pathlib import Path
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]; TT=('战前','入场','交战','混合')
FR=lambda t,n=3,x=1:{'scope':'self_and_front','count':n,'timing':t,**({'times':x} if x>1 else {})}
def kk(n): return {'knight_king':FR('on_enter',n),'knight_king_awakened':FR('on_enter',n,2)}
V={'现在':{},'骑士王前三位':kk(3),'骑士王前四位':kk(4),'圣杯前三位':{'holy_grail':FR('on_enter')},'两张都前三位':{**kk(3),'holy_grail':FR('on_enter')}}
def mk(ch):
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW)
    for c in a+b:
        if c['id'] in ch: assert 'extra_round' in c['special_skills']; c['special_skills']['extra_round']=ch[c['id']]
    Path(f'{"/tmp/bot-lab"}/v_k.json').write_text(json.dumps(a)); E=Engine('/tmp/bot-lab/v_k.json',json.dumps(b)); return E,{c:i for i,c in enumerate(E.ids())}
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,e) in enumerate(l): X[i,k]=ix[u],ix.get(e or '',-1)
    return X
def solve(M,T=2500):
    n=len(M); r=np.zeros(n); tot=np.zeros(n); P=M-.5
    for t in range(1,T+1):
        x=r/r.sum() if r.sum()>0 else np.full(n,1/n); u=P@x; r=np.maximum(r+u-x@u,0); tot+=t*x
    return tot/tot.sum()
Q={}
for t in('5-4-33','6-4-44','6-5-50','7-5-66','7-5-85'):
    s=json.loads(Path(f'/tmp/bot-lab/assist/tiers_new/{t}.json').read_text()); I=[i for i,_ in s['mix']]; rng=np.random.default_rng(1); I=list(dict.fromkeys(I+list(range(len(s['pool'])-400,len(s['pool'])))))
    if len(I)>1100: I=[I[i] for i in rng.choice(len(I),1100,replace=False)]
    L=[[[u,e or ''] for u,e in s['pool'][i]] for i in I]; L=[l for l in L if ab.known(l)]; rows=S.classify([{'lineup':l,'i':i} for i,l in enumerate(L)],ab,rng); ty=['']*len(L)
    for r in rows: ty[r['i']]=tm(r)
    Q[t]=(L,np.array(ty),np.array([[c in {base(x) for u in l for x in u if x} for c in('knight_king','holy_grail')] for l in L]))
bots=[r for run in('tS2','tS5') for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup']) and r['turn']>=16]; rng=np.random.default_rng(2); bots=S.classify([bots[i] for i in rng.choice(len(bots),1500,replace=False)],ab,rng)
for tag,ch in V.items():
    E,ix=mk(ch); print('##',tag)
    for t,(L,ty,h) in Q.items():
        X=enc(ix,L); M=np.asarray(E.cross(X,X),float); M=(M+1-M.T)/2; x=solve(M); o=[]
        for q in TT:
            k=ty==q; rest=~k; o.append(f"{q}{x[k].sum():.0%}")
        k=ty=='入场'; vs=[f"打{q}{(x[k]/x[k].sum())@M[np.ix_(k,ty==q)]@(x[ty==q]/x[ty==q].sum()):.0%}" for q in TT if q!='入场' and x[k].sum()>.01 and x[ty==q].sum()>.01]
        print('  均衡',t,' '.join(o),f"骑士王{x[h[:,0]].sum():.0%} 圣杯{x[h[:,1]].sum():.0%} | 入场"," ".join(vs))
    X=enc(ix,[r['lineup'] for r in bots]); m=np.asarray(E.cross(X,X[:500])).mean(1); print('  人机16回合起',' '.join(f"{q}{m[[tm(r)==q for r in bots]].mean():.0%}" for q in TT),end=' | ')
    for card,kd in(('knight_king',0),('holy_grail',1)):
        peers=[c for c,v in CARDS.items() if v['type']==CARDS[card]['type'] and v['star']==5]; g=np.random.default_rng(4); sp=[(r['lineup'],i) for r in bots for i,u in enumerate(r['lineup']) if base(u[kd]) in peers and not u[0].endswith('_awakened')]; sp=[sp[i] for i in g.choice(len(sp),110,replace=False)]; z=[]
        for c in peers:
            Y=[]
            for l,i in sp:
                n=[list(u) for u in l]; n[i][kd]=c
                if kd==0: u=n.pop(i); Y+=[[*n[:j],u,*n[j:]] for j in(0,2,4,len(n))]
                else: Y+=[[[u[0],(c if j==q else (l[q][1] if j==i else u[1]))] for j,u in enumerate(l)] for q in(0,min(2,len(l)-1),min(4,len(l)-1),len(l)-1)]
            z.append(np.asarray(E.cross(enc(ix,Y),X[:120])).mean(1).reshape(-1,4).max(1).mean())
        z=np.array(z); j=peers.index(card); print(f"{name(card)}第{(z>z[j]).sum()+1}/{len(z)}（{z[j]-np.median(z):+.1%}）",end=' ')
    print(flush=True)
