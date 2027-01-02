"""同星级顶替，阵容和对手都从均衡里抽（改前的卡牌数据）。参数：old|new 档 对手(全部/腐蚀/集结) 牌…"""
import sys,json
from pathlib import Path
import numpy as np
arm,tier,foe,*cards=sys.argv[1:]
D=Path('/tmp/bot-lab/assist')
import autochess_engine
from autochess_tools.bots import swap as S, assist as A
from autochess_tools.data import name
RAW=json.loads((D/'h_cards.json').read_text())
for c in RAW: S.CARDS[c['id']].clear(); S.CARDS[c['id']].update(c)
AW=json.loads((D/'h_aw.json').read_text())
E=autochess_engine.Engine(str(D/'h_cards.json'),json.dumps(AW)); ix={c:i for i,c in enumerate(E.ids())}
s=json.loads((D/f'tiers_{arm}/{tier}.json').read_text()); w=np.array([x for _,x in s['mix']]); w/=w.sum()
L=[[[u,e or ''] for u,e in s['pool'][i]] for i,_ in s['mix']]
def rt(l):
    r={'lineup':l}; r['route']=A.route(r); return A.FINE[A.fine(r)]
R=np.array([rt(l) for l in L]); rng=np.random.default_rng(4)
def enc(Z):
    X=np.full((len(Z),7,2),-1,np.int32)
    for i,l in enumerate(Z):
        for k,(u,e) in enumerate(l): X[i,k]=ix[u],ix.get(e,-1)
    return X
p=w if foe=='全部' else w*(R==foe); p=p/p.sum()
F=enc([L[i] for i in rng.choice(len(L),200,p=p)])
pick=[L[i] for i in rng.choice(len(L),400,p=w)]
for card in cards:
    k0=0 if S.CARDS[card]['type']=='character' else 1; star=S.CARDS[card]['star']
    peers=[c for c,v in S.CARDS.items() if v['type']==S.CARDS[card]['type'] and v['star']==star and c in ix]
    sp=[(l,k) for l in pick for k in range(len(l)) if l[k][k0] in S.CARDS and S.CARDS[l[k][k0]]['star']==star and not l[k][0].endswith('_awakened')]
    sp=[sp[i] for i in rng.permutation(len(sp))[:130]]
    if len(sp)<25: print(arm,tier,foe,name(card),'位置太少',len(sp)); continue
    T=np.zeros((len(sp),len(peers)))
    for j,q in enumerate(peers):
        tr=[S.options(l,k,q) for l,k in sp]; v=np.asarray(E.cross(enc([x for t in tr for x in t]),F)).mean(1); e=np.cumsum([0,*map(len,tr)])
        T[:,j]=[v[a:b].max() for a,b in zip(e,e[1:])]
    m=T.mean(0); o=list(np.argsort(-m)); j=peers.index(card)
    print(arm,tier,foe,f"{name(card)} {m[j]-np.median(m):+.3f} 第{o.index(j)+1}/{len(peers)} 前三 "+'、'.join(name(peers[i]) for i in o[:3]),f"({len(sp)}处)")
