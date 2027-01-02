import json,copy
import numpy as np
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]
def g(c): return next(x for x in RAW+AW if x['id']==c)
VV={}
def add(tag,src,p=0,r=0,gr=None):
    n=copy.deepcopy(g(src)); n['id']=f'x{len(VV)}'; n['strength']+=p; n['skills_1']['rage']=r or n['skills_1']['rage']
    if gr: n['special_skills']['grant']['amount']=gr
    VV[n['id']]=(tag,n); return n['id']
P=[('熊猫 现在','panda_hero'),('熊猫 狂暴10',add('','panda_hero',r=10)),('熊猫 狂暴12',add('','panda_hero',r=12)),('熊猫 力15狂暴10',add('','panda_hero',p=3,r=10)),
('白狼 现在','white_wolf_king'),('白狼 成长4',add('','white_wolf_king',gr=4)),('白狼 成长5',add('','white_wolf_king',gr=5)),('白狼 成长6',add('','white_wolf_king',gr=6)),('白狼 成长4狂暴10',add('','white_wolf_king',r=10,gr=4)),('白狼 成长5狂暴10',add('','white_wolf_king',r=10,gr=5)),('白狼 力20狂暴10',add('','white_wolf_king',p=4,r=10))]
aw=g('white_wolf_king_awakened'); ap=g('panda_hero_awakened'); PA=[('觉醒熊猫 现在','panda_hero_awakened'),('觉醒熊猫 狂暴×1.5',add('','panda_hero_awakened',r=int(ap['skills_1']['rage']*1.5))),('觉醒白狼 现在','white_wolf_king_awakened'),('觉醒白狼 成长8',add('','white_wolf_king_awakened',gr=8)),('觉醒白狼 成长10',add('','white_wolf_king_awakened',gr=10))]
E=Engine(str(REPO/'data/cards.json'),json.dumps(AW+[v[1] for v in VV.values()])); ix={c:i for i,c in enumerate(E.ids())}
def enc(L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
peers=[c for c,v in CARDS.items() if v['type']=='character' and v['star']==4]; res={}
for lab,(a,b) in {'7–10':(7,10),'11–13':(11,13),'16起':(16,99)}.items():
    T=[r for run in('gS','gSr','gS2') for r in load(run) if r['t']=='turn' and r['lineup'] and a<=r['turn']<=b and ab.known(r['lineup'])]; S.SAMPLE=9000; s=S.classify(T,ab,np.random.default_rng(2)); en=[r for r in s if tm(r)=='交战']; q=np.random.default_rng(3); foe=enc([s[i]['lineup'] for i in q.choice(len(s),200,replace=False)])
    combo=[r for r in en if any(base(u)=='tiger_king' for u,_ in r['lineup'])]
    full=[r for r in combo if any(base(u)=='phoenix' for u,_ in r['lineup'])]
    for who,Z in(('交战',en),('有虎王',combo),('虎王+玄凤',full)):
        sp=[(r['lineup'],i) for r in Z for i,u in enumerate(r['lineup']) if u[0] in peers]
        if len(sp)<60: print(lab,who,'太少',len(sp)); continue
        sp=[sp[i] for i in q.choice(len(sp),min(130,len(sp)),replace=False)]; val={}
        for c in peers+[x for _,x in P+PA]:
            if c in val: continue
            Y=[];cut=[0]
            for l,i in sp:
                for j in range(len(l)): n=[list(u) for u in l]; u=n.pop(i); u[0]=c; Y.append([*n[:j],u,*n[j:]])
                cut.append(len(Y))
            v=np.asarray(E.cross(enc(Y),foe)).mean(1); val[c]=np.mean([v[m:z].max() for m,z in zip(cut,cut[1:])])
        med=np.median([val[c] for c in peers]); o=sorted((val[c] for c in peers),reverse=True)
        print(f"## {lab} {who}（第1名{o[0]-med:+.1%}）",'；'.join(f"{t} 第{1+sum(x>val[c] for x in o)}({val[c]-med:+.1%})" for t,c in P),'| 觉醒',' '.join(f"{t}{val[c]-med:+.1%}" for t,c in PA),flush=True)
