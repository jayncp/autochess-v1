"""边际校准：同一套阵容随机换一张牌、换装备、换位置，离线打出胜率变化，拿来校估算的分量。
参数：存盘名 明细…；生成数据存 npz"""
import json,sys
import numpy as np
from multiprocessing import Pool
from autochess_tools.bots import estimate as E, calibrate as C, styles as S
from autochess_tools.bots.report import CARDS,load,base
OUT=sys.argv[1]; SEED=int(sys.argv[2]); RUNS=sys.argv[3:]; N=3600; V=16
def feats(l): n,(p,b)=len(l),E.features(l); return n,p,b
if __name__=='__main__':
    rng=np.random.default_rng(11); ab=S.Ablation(); ab.parts={}
    T=[]
    for run in RUNS: T+=[r for r in load(run) if r['t']=='turn' and 6<=r['turn']<=20 and r['lineup'] and ab.known(r['lineup'])]
    st=lambda t:0 if t<=10 else 1 if t<=15 else 2
    by=[[r for r in T if st(r['turn'])==k] for k in range(3)]
    def val(l): return sum(CARDS[base(u)]['star']*(3 if u.endswith('_awakened') else 1)+(CARDS[base(e)]['star'] if e else 0) for u,e in l)
    eq=[]
    for t in('5-4-33','6-4-44','6-5-50','7-5-66','7-5-85'):
        q=json.load(open(f'/tmp/bot-lab/assist/tiers_new/{t}.json')); w=np.array([x for _,x in q['mix']]); ii=rng.choice(len(w),900,p=w/w.sum()); eq+=[[[u,e or ''] for u,e in q['pool'][q['mix'][i][0]]] for i in ii]
    eq=[{'lineup':l} for l in eq if ab.known(l)]
    for lo,hi in((28,47),(47,62),(62,120)):
        a=[x for x in eq if lo<=val(x['lineup'])<hi]; b=[x for x in T if lo<=val(x['lineup'])<hi]; z=[b[i] for i in rng.choice(len(b),min(len(b),len(a)))]
        for x in [b[i] for i in rng.choice(len(b),min(len(b),len(a)))]:
            l=[list(u) for u in x['lineup']]; at=rng.choice(len(l),2,replace=False)
            if len(l)>=5: l[at[0]][0]='tiger_king'; l[at[1]][0]='phoenix'; z.append({'lineup':l})
        by.append(a+z)
    full=S.Ablation(); panels=[]
    for g in by:  # 每个阶段四组对手：全部、靠腐蚀的、靠集结振奋的、靠防守和交战的
        sm=[g[i] for i in rng.choice(len(g),1500,replace=False)]; _,d=full.drops([r['lineup'] for r in sm],[g[i]['lineup'] for i in rng.choice(len(g),80)])
        G=list(S.GAINS); pick=lambda idx:[sm[i]['lineup'] for i in idx]
        cor=np.argsort(-d[:,G.index('腐蚀')])[:90]; ral=np.argsort(-d[:,G.index('集结')])[:90]; eng=np.argsort(-d[:,len(G)+2])[:90]
        panels.append([ab.encode(pick(rng.choice(1500,90,replace=False))),ab.encode(pick(cor)),ab.encode(pick(ral)),ab.encode(pick(eng))])
    peers={}
    for c,v in CARDS.items(): peers.setdefault((v['type'],v['star']),[]).append(c)
    groups=[];L=[];kind=[]; rng=np.random.default_rng(100+SEED)
    for g in range(N):
        k=g%6; l=[list(u) for u in by[k][rng.integers(len(by[k]))]['lineup']]; L.append(l); groups.append((SEED*100000+g,k)); kind.append('')
        for v in range(V):
            m=[list(u) for u in l]; i,j=rng.integers(len(l),size=2); w=v%4
            if w in(0,1):  # 换一张同星或差一星的，放到随便一位
                slot=0 if w==0 or not any(u[1] for u in m) else 1
                if slot: i=int(rng.choice([a for a,u in enumerate(m) if u[1]]))
                old=m[i][slot]
                if base(old) not in CARDS or old.endswith('_awakened'): continue
                c=CARDS[old]; pool=peers.get((c['type'],c['star']+int(rng.integers(-1,2))),[])
                if not pool: continue
                new=pool[rng.integers(len(pool))]; m[i][slot]=new; kind.append(new)
                if slot==0: m.insert(j,m.pop(i))
            elif w==2: m.insert(j,m.pop(i)); kind.append('位')
            else: m[i][1],m[j][1]=m[j][1],m[i][1]; kind.append('装')
            L.append(m); groups.append((SEED*100000+g,k))
    groups=np.array(groups); X=ab.encode(L); W=np.zeros((len(L),4))
    for k in range(6):
        s=groups[:,1]==k
        for q in range(4): W[s,q]=np.asarray(ab.engine.cross(X[s],panels[k][q])).mean(1)
    F=[feats(l) for l in L]
    np.savez_compressed(OUT,g=groups[:,0],k=groups[:,1],W=W,n=np.array([f[0] for f in F]),p=np.array([f[1] for f in F]),b=np.array([f[2] for f in F]),kind=np.array(kind),X=X.astype(np.int16),ids=np.array(ab.engine.ids()[:]))
    print(len(L))
