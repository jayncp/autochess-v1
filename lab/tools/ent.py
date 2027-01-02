import json,copy
import numpy as np
from collections import Counter,defaultdict
from pathlib import Path
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]; TT=('战前','入场','交战','混合')
T=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(('kS','kSr','tS2','tS5')) for r in load(run) if r['t']=='turn' and r['lineup'] and r['turn']>=14 and ab.known(r['lineup'])]
s=S.classify(T,ab,np.random.default_rng(3)); has=lambda r:{base(c) for u in r['lineup'] for c in u if c}
w=defaultdict(list); n=Counter()
g=lambda h:('骑士王' if 'knight_king' in h else '')+('圣杯' if 'holy_grail' in h else '') or '都没有'
for a,b,p in AS.fights(s,range(14,99)):
    if not .9<a['value']/max(b['value'],1)<1.1: continue
    for x,y,z in((a,b,p),(b,a,1-p)):
        if tm(x)=='入场' and tm(y)!='入场': w[g(has(x))].append(z); [w['无'+c].append(z) for c in('arbiter','chanter','yum_kaax') if c not in has(x)]; [w['有'+c].append(z) for c in('arbiter','chanter','yum_kaax') if c in has(x)]
e=[r for r in s if tm(r)=='入场']; n.update(g(has(r)) for r in e)
print('14回合起 入场阵容',len(e),'打非入场 实战胜率',' '.join(f"{k} 占{n[k]/len(e):.0%} 胜{np.mean(w[k]):.0%}({len(w[k])})" for k in('骑士王圣杯','骑士王','圣杯','都没有')))
print('  按别的牌',' '.join(f"{name(c)} 有{np.mean(w['有'+c]):.0%}({len(w['有'+c])})/无{np.mean(w['无'+c]):.0%}({len(w['无'+c])})" for c in('arbiter','chanter','yum_kaax')))
aw=sum('knight_king_awakened' in {u for u,_ in r['lineup']} for r in s); print('骑士王出场',sum('knight_king' in has(r) for r in s),'其中觉醒',aw,'圣杯',sum('holy_grail' in has(r) for r in s),'两件圣杯以上',sum(sum(base(q)=='holy_grail' for _,q in r['lineup'] if q)>1 for r in s),'总',len(s))
FR=lambda n,x=1:{'scope':'self_and_front','count':n,'timing':'on_enter',**({'times':x} if x>1 else {})}
def ex(d): return lambda c: c['special_skills'].__setitem__('extra_round',d[c['id']]) if c['id'] in d else None
def st(i,k,v): 
    def f(c):
        if c['id']!=i: return
        if k=='gain': c['special_skills']['on_timing_gain_all']['amount']=v
        elif k=='grant': c['special_skills']['grant']['amount']=v
        elif k=='raise': c['special_skills']['raise_skills']['amount']=v
    return f
def drop(cid):
    def f(c):
        if base(c['id'])==cid:
            for k in('special_skills','skills_1','skills_2'):
                if k in c: del c[k]
    return f
K3=ex({'knight_king':FR(3),'knight_king_awakened':FR(3,2)}); G3=ex({'holy_grail':FR(3)})
V={'现在（前四位）':[],'骑士王前三位':[K3],'圣杯前三位':[G3],'两张前三位':[K3,G3],'神裁者+4→+3':[st('arbiter','gain',3),st('arbiter_awakened','gain',6)],'圣咏者集结2→1':[st('chanter','grant',1),st('chanter_awakened','grant',2)],'尤姆+2→+1':[st('yum_kaax','raise',1)],'骑士王三位+神裁者+3':[K3,st('arbiter','gain',3),st('arbiter_awakened','gain',6)]}
V|={'去掉 '+name(c):[drop(c)] for c in('knight_king','holy_grail','arbiter','chanter','yum_kaax','rafflesia','general','petrifying_eye')}
rng=np.random.default_rng(2); pick=[s[i] for i in rng.choice(len(s),1500,replace=False)]; ty=np.array([tm(r) for r in pick])
def enc(ix,L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
def eng(fs):
    a,b=copy.deepcopy(RAW),copy.deepcopy(AW)
    for c in a+b:
        for f in fs: f(c)
    Path('/tmp/bot-lab/v_e.json').write_text(json.dumps(a)); E=Engine('/tmp/bot-lab/v_e.json',json.dumps(b)); return E,{c:i for i,c in enumerate(E.ids())}
for tag,fs in V.items():
    E,ix=eng(fs); X=enc(ix,[r['lineup'] for r in pick]); m=np.asarray(E.cross(X,X[:400])); ne=ty[:400]!='入场'; print(f"{tag:　<12}",' '.join(f"{q}{m[ty==q].mean():.0%}" for q in TT),f"| 入场打非入场{m[np.ix_(ty=='入场',ne)].mean():.1%}",end='')
    if not tag.startswith('去掉'):
        # 骑士王（含觉醒）和圣杯各自的价值：同一批入场阵容里，把 5★ 角色/装备换成它
        en=[r['lineup'] for r,t in zip(pick,ty) if t=='入场']; z=[]
        for c,kd in(('knight_king',0),('knight_king_awakened',0),('holy_grail',1)):
            d=[]
            for l in en[:150]:
                k=[i for i,u in enumerate(l) if base(u[kd]) in CARDS and CARDS[base(u[kd])]['star']==5 and base(u[kd])!=base(c)]
                if not k: continue
                i=k[0]; Y=[]
                l0=[list(u) for u in l]
                if kd==0:
                    for j in range(len(l)): n_=[list(u) for u in l]; u=n_.pop(i); u[0]=c; Y.append([*n_[:j],u,*n_[j:]])
                else:
                    for j in range(len(l)): n_=[list(u) for u in l]; n_[i][1]=n_[j][1]; n_[j][1]=c; Y.append(n_)
                v=np.asarray(E.cross(enc(ix,[l0]+Y),X[:150])).mean(1); d.append(v[1:].max()-v[0])
            z.append(f"{'觉醒' if 'awak' in c else ''}{name(base(c))}{np.mean(d):+.1%}({len(d)})")
        print(' | 换进入场阵容',' '.join(z),end='')
    print(flush=True)
