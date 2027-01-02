"""混合校准：同一回合（或同一价值档）的阵容按路数匀着抽，离线对打出胜负，拿来校准分量。
参数：sq（加不加腐蚀的平方项） eq 占几成"""
import json,sys
from pathlib import Path
import numpy as np
from multiprocessing import Pool
from autochess_tools.bots import calibrate as C, estimate as E, assist as AS
from autochess_tools.bots.report import load
from autochess_tools.data import REPO
from autochess_engine import Engine
SQ,EQ=int(sys.argv[1]),float(sys.argv[2]); N=int(sys.argv[3]) if len(sys.argv)>3 else 36000
D=Path('/tmp/bot-lab/assist'); rng=np.random.default_rng(5)
AW=json.loads((REPO/'data/awakened.json').read_text()); E0=Engine(str(REPO/'data/cards.json'),json.dumps(AW)); ix={c:i for i,c in enumerate(E0.ids())}
def rt(l):
    r={'lineup':l}; r['route']=AS.route(r); return r['route']
def enc(Z):
    X=np.full((len(Z),7,2),-1,np.int32)
    for i,l in enumerate(Z):
        for k,(u,e) in enumerate(l): X[i,k]=ix[u],ix.get(e,-1)
    return X
def rows(run):
    return [(r['turn'],r['seed'],r['lineup'],rt(r['lineup'])) for r in load(run) if r['t']=='turn' and 6<=r['turn']<=20 and r['lineup'] and all(c=='' or c in ix for u in r['lineup'] for c in u)]
def feat(l): return (len(l),*E.features(l))
if __name__=='__main__':
    with Pool(2) as pool:
        R=[x for z in pool.map(rows,['old_f','old_b','old_fond','old_c1likes']) for x in z if x[3]>=0]
        # 抽样：每个回合里按路数匀着（稀的路最多放大 8 倍）
        by={}
        for i,(t,s,l,k) in enumerate(R): by.setdefault(t,[]).append(i)
        pairs=[]
        per=int(N*(1-EQ)/len(by))
        for t,ids in by.items():
            k=np.array([R[i][3] for i in ids]); cnt=np.bincount(k,minlength=8); w=np.minimum(1/np.maximum(cnt,1),8/len(ids)*1.0)[k]; w/=w.sum()
            a=rng.choice(ids,per,p=w); b=rng.choice(ids,per,p=w); pairs+=[(R[i][2],R[j][2],R[i][3],R[j][3],(R[i][1]%3==0)) for i,j in zip(a,b) if (R[i][1]%3==0)==(R[j][1]%3==0)]
        for t in('5-4-33','6-4-44','6-5-50','7-5-66','7-5-85'):
            s=json.loads((D/f'tiers_old/{t}.json').read_text()); P=[[[u,e or ''] for u,e in l] for l in s['pool'][-2500:]]; P=[l for l in P if rt(l)>=0]; k=[rt(l) for l in P]; cnt=np.bincount(k,minlength=8); w=np.minimum(1/np.maximum(cnt,1),8/len(P))[k]; w/=w.sum(); v=rng.random(len(P))<1/3
            a=rng.choice(len(P),int(N*EQ/5),p=w); b=rng.choice(len(P),int(N*EQ/5),p=w); pairs+=[(P[i],P[j],k[i],k[j],v[i]) for i,j in zip(a,b) if v[i]==v[j]]
        ar,br=enc([p[0] for p in pairs]),enc([p[1] for p in pairs])
        res=np.concatenate([np.diag(np.asarray(E0.cross(ar[i:i+50],br[i:i+50]))) for i in range(0,len(pairs),50)])
        keep=res!=.5; pairs=[p for p,q in zip(pairs,keep) if q]; won=res[keep]>.5
        fa=pool.map(feat,[p[0] for p in pairs],200); fb=pool.map(feat,[p[1] for p in pairs],200)
    n1,p1,b1=(np.array(x) for x in zip(*fa)); n2,p2,b2=(np.array(x) for x in zip(*fb)); r1=np.array([p[2] for p in pairs]); r2=np.array([p[3] for p in pairs]); val=np.array([p[4] for p in pairs]); train=~val
    nh=len(E.HITS); START=C.START.copy(); LAB=list(C.LABELS); nb=len(C.BODY)
    if SQ: START=np.r_[START,.3]; LAB.append('corrode_sq')
    def lw(w,n,p,b):
        g,h,bl=np.split(w[:len(C.START)-3],[nb,nb+nh]); H,B,S=w[len(C.START)-3:len(C.START)]
        blow=B+S*b[:,:,0].sum(1)/n; cap=H*blow[:,None]; tall=(np.array(E.PLACE)*cap*np.log1p(b@np.r_[1,g]/cap)).sum(1)
        t=1+tall+p[:,:nh]@h+blow*(p[:,nh:]@bl)
        if SQ: t=t+w[-1]*p[:,0]**2/100
        return np.log(t)
    def logit(x):
        w=START*np.exp(x[:-1]); return np.exp(x[-1])*(lw(w,n1,p1,b1)-lw(w,n2,p2,b2))
    def solve(free):
        x=np.r_[np.zeros(len(START)),np.log(4.)]; rg=np.diag(np.r_[np.full(len(START),C.RIDGE),0.])[np.ix_(free,free)]*train.sum()
        for _ in range(14):
            d=logit(x); p=1/(1+np.exp(-d)); J=np.column_stack([(logit(x+1e-4*np.eye(len(x))[k])-d)/1e-4 for k in free])[train]; w=(p*(1-p))[train]
            x[free]+=np.clip(np.linalg.solve(J.T@(w[:,None]*J)+rg,J.T@(won-p)[train]-rg@x[free]),-.3,.3)
        return x
    print(len(won),'场 验证',val.sum())
    base=np.array([*range(0)],int)
    for title,x in(('现在',solve(np.array([len(START)]))) ,('校准',solve(np.arange(len(START)+1)))):
        d=logit(x); p=1/(1+np.exp(-d)); loss=-np.log(np.where(won,p,1-p))[val].mean()
        lean=[]
        for k,g in enumerate(AS.GROUPS):
            sg=((r1==k)*1-(r2==k)*1)[val]; lean.append(f"{g}{((won-p)[val]*sg).sum()/max(1,np.abs(sg).sum()):+.1%}({np.abs(sg).sum()})")
        print(f"{title}：损失{loss:.4f} 猜对{((d>0)==won)[val].mean():.1%} 实际比估的多赢",' '.join(lean))
    for l,o,z in zip(LAB,START,START*np.exp(x[:-1])): print(f"  {l:15}{o:6.2f} → {z:5.2f}")
