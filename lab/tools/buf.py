import json,copy
import numpy as np
from pathlib import Path
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load
from autochess_tools.data import REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]; TT=('战前','入场','交战','混合')
def sets(**k):
    def f(c):
        for i,g in k.items():
            if c['id'] in(i,i+'_awakened'): g(c,c['id'].endswith('_awakened'))
    return f
def pw(n): return lambda c,a: c.__setitem__('strength',c['strength']+n)
V={'现在（骑三+神裁3）':[],'玄凤神佑1→2':[sets(phoenix=lambda c,a:c['special_skills']['bless'].__setitem__('amount',3 if a else 2))],'玄凤支援4→8':[sets(phoenix=lambda c,a:c['skills_1'].__setitem__('support',8))],'玄凤战斗力+6':[sets(phoenix=pw(6))],'虎王前三→前四':[sets(tiger_king=lambda c,a:c['special_skills']['extra_round'].__setitem__('count',4))],'虎王狂暴4→6':[sets(tiger_king=lambda c,a:c['skills_1'].__setitem__('rage',6))],'虎王战斗力+6':[sets(tiger_king=pw(6))],'神鞭战斗力+5':[sets(tiger_tail_whip=pw(5))],'二郎狂暴6→8':[sets(erlang=lambda c,a:c['skills_1'].__setitem__('rage',8))]}
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
D={}
for lab in('11–15','16 起'):
    T=[r for run in('lS','lSr') for r in load(run) if r['t']=='turn' and r['lineup'] and r['turn'] in S.STAGES[lab] and ab.known(r['lineup'])]; S.SAMPLE=4500; rng=np.random.default_rng(2); s=S.classify(T,ab,rng); g={t:[r['lineup'] for r in s if tm(r)==t][:400] for t in TT}; D[lab]=(g,[r['lineup'] for r in s[:400]],[l for l in g['交战'] if any(u.startswith('tiger_king') for u,_ in l)],[l for l in g['交战'] if any(u.startswith('phoenix') for u,_ in l)])
for tag,fs in V.items():
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW)
    for c in a+b:
        for f in fs: f(c)
    Path(str(REPO/'..'/'v_b.json')).write_text(json.dumps(a)); E=Engine(str(REPO/'..'/'v_b.json'),json.dumps(b)); ix={c:i for i,c in enumerate(E.ids())}; o=[]
    for lab,(g,al,tk,px) in D.items():
        F=enc(ix,al); m={t:np.asarray(E.cross(enc(ix,l),F)).mean() for t,l in g.items()}; o.append(f"{lab} "+' '.join(f"{t}{v:.1%}" for t,v in m.items())+f" 交战打入场{np.asarray(E.cross(enc(ix,g['交战']),enc(ix,g['入场']))).mean():.1%} 带虎王{np.asarray(E.cross(enc(ix,tk),F)).mean():.1%} 带玄凤{np.asarray(E.cross(enc(ix,px),F)).mean():.1%}({len(px)})")
    print(tag,'\n   ','\n    '.join(o),flush=True)
