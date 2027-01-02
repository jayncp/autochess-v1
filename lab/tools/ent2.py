import json,copy
import numpy as np
from collections import defaultdict,Counter
from pathlib import Path
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load,base
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]; TT=('战前','入场','交战','混合'); has=lambda r:{base(c) for u in r['lineup'] for c in u if c}
def on(i,g):
    return lambda c: g(c,c['id'].endswith('_awakened')) if base(c['id'])==i else None
sp=lambda k,f,n,a=None: (lambda c,w: c['special_skills'][k].__setitem__(f,(a if w and a is not None else n)))
pw=lambda n: (lambda c,w: c.__setitem__('strength',max(0,c['strength']-n)))
def fr(n): return lambda c,w: c['special_skills'].__setitem__('extra_round',{'scope':'self_and_front','count':n,'timing':'on_enter',**({'times':2} if w else {})})
V={'现在':[],'圣咏者集结2→1(觉醒4→2)':[on('chanter',sp('grant','amount',1,2))],'圣咏者集结2→1(觉醒4→3)':[on('chanter',sp('grant','amount',1,3))],'圣咏者振奋2→1':[on('chanter',lambda c,w:c['skills_1'].__setitem__('inspire',1))],'圣咏者战斗力-4':[on('chanter',pw(4))],'圣杯战斗力10→5':[on('holy_grail',pw(5))],'圣杯战斗力10→0':[on('holy_grail',pw(10))],'圣杯前四位':[on('holy_grail',fr(4))],'圣杯前三位':[on('holy_grail',fr(3))],'骑士王前两位':[on('knight_king',fr(2))],'尤姆+2→+1':[on('yum_kaax',sp('raise_skills','amount',1))],'大王花伤害10→8':[on('rafflesia',sp('damage_targets','amount',8,12))],'神裁者+3→+2':[on('arbiter',sp('on_timing_gain_all','amount',2,4))]}
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
D={}
for lab,(a,b) in {'10–12':(10,12),'13–15':(13,15),'16起':(16,99)}.items():
    T=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(('mS','mSr')) for r in load(run) if r['t']=='turn' and r['lineup'] and a<=r['turn']<=b and ab.known(r['lineup'])]; S.SAMPLE=10**6; s=S.classify(T,ab,np.random.default_rng(2)); w=defaultdict(lambda:[[],[]])
    for x0,y0,p in AS.fights(s,range(a,b+1)):
        if .9<x0['value']/max(y0['value'],1)<1.1:
            for x,y,z in((x0,y0,p),(y0,x0,1-p)):
                if tm(x)=='入场' and tm(y)!='入场':
                    h=has(x); [w[c][c in h].append(z) for c in('holy_grail','knight_king','chanter','arbiter','yum_kaax','rafflesia','general','charge','phantom_blade')]
    e=[r for r in s if tm(r)=='入场']; print(lab,'入场实战 有它/没它',' '.join(f"{name(c)}{np.mean(v[1]):.0%}/{np.mean(v[0]):.0%}(带{sum(c in has(r) for r in e)/len(e):.0%})" for c,v in w.items() if len(v[1])>60 and len(v[0])>60))
    g=np.random.default_rng(3); q=[s[i] for i in g.choice(len(s),1500,replace=False)]; D[lab]=([r['lineup'] for r in q],np.array([tm(r) for r in q]))
for tag,fs in V.items():
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW)
    for c in a+b:
        for f in fs: f(c)
    Path('/tmp/bot-lab/v_2.json').write_text(json.dumps(a)); E=Engine('/tmp/bot-lab/v_2.json',json.dumps(b)); ix={c:i for i,c in enumerate(E.ids())}; o=[]
    for lab,(L,ty) in D.items():
        X=enc(ix,L); m=np.asarray(E.cross(X,X[:450])); o.append(f"{lab} 入场打别人{m[np.ix_(ty=='入场',ty[:450]!='入场')].mean():.1%} 战前{m[ty=='战前'].mean():.0%} 交战{m[ty=='交战'].mean():.0%} 混合{m[ty=='混合'].mean():.0%}")
    print(f"{tag:　<16}",' | '.join(o),flush=True)
