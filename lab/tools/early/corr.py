import re,sys
which=sys.argv[1]; sys.argv=sys.argv[:1]
src=open('/tmp/bot-lab/assist/meta.py').read().replace('RAYON_NUM_THREADS"]="6"','RAYON_NUM_THREADS"]="3"')
head=src[:src.index('pick=sys.argv[1:]')]; exec(head)
RAW=json.loads((D/'h_cards.json').read_text()); AW=json.loads((D/'h_aw.json').read_text())
from autochess_tools.bots.report import CARDS
for c in RAW: CARDS[c['id']].clear(); CARDS[c['id']].update(c)
from autochess_tools.bots.estimate import worth
from autochess_tools.bots.report import load
def put(cid,key=None,val=None,clr=None):
    def g(c):
        if c["id"]!=cid: return
        if key: [d.__setitem__(key,val) for d in skills(c) if key in d]
        if clr: c["special_skills"]["clear_skills"]["count"]=clr
    return g
fs=[] if which=="现在" else [put("petrifying_eye",clr=1),put("medusa",clr=1),put("medusa_awakened",clr=2),put("general","rally",5),put("general_awakened","rally",10),put("general_token","rally",5)]
a,b=copy.deepcopy(RAW),copy.deepcopy(AW)
for c in a+b:
    for g in fs: g(c)
h=tempfile.NamedTemporaryFile("w",suffix=".json",delete=False); h.write(json.dumps(a)); h.close()
E=Engine(h.name,json.dumps(b)); ix={c:i for i,c in enumerate(E.ids())}
def enc(L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for j,(u,e) in enumerate(l): X[i,j]=ix[u],ix.get(e or "",-1)
    return X
def corr(l): # 腐蚀占的星数比例、几张
    t=np.zeros(len(A.GROUPS)); n=0
    for u in l:
        for c in u:
            if c: v=A.leaning(c); t+=v; n+=v[0]>0
    return t[0]/max(t.sum(),1e-9),n
bots=[r for r in load("new_c") if r["t"]=="turn" and r["turn"]>=14 and r["lineup"] and all(c=="" or c in ix for u in r["lineup"] for c in u)]
rng=np.random.default_rng(2)
print("##",which)
G=[0,1,2,4,6,7]
for t,(L,f) in pools.items():
    X=enc(L); M=np.asarray(E.cross(X,X),float); M=(M+1-M.T)/2; x=solve(M)
    cs=[corr(l) for l in L]; has=np.array([n>0 for _,n in cs]); sh=np.array([s for s,_ in cs]); n=np.array([n for _,n in cs]); k=f==0
    w=x[k]/x[k].sum()
    print(t,f"主路腐蚀{x[k].sum():.0%} 有任意腐蚀牌{x[has].sum():.0%} 三张以上{x[n>=3].sum():.0%} | 主路腐蚀的阵容里：腐蚀占星数{w@sh[k]:.0%}、{w@n[k]:.1f}张 | 分布", " ".join(f"{A.FINE[i]}{x[f==i].sum():.0%}" for i in G))
    def q(i,j):
        a,b=f==i,f==j
        return (x[a]/x[a].sum())@M[np.ix_(a,b)]@(x[b]/x[b].sum()) if x[a].sum()>.01 and x[b].sum()>.01 else np.nan
    print("   腐蚀对各路胜率"," ".join(f"{A.FINE[j]}{q(0,j):.0%}" for j in G[1:]))
    C=Counter()
    for v,l in zip(w,[l for l,z in zip(L,k) if z]):
        for c in {base(c) for u in l for c in u if c}: C[c]+=v
    from autochess_tools.data import name
    print("   核心牌","、".join(f"{name(c)}{v:.0%}" for c,v in C.most_common(8)))
    # 眼光：同一档（金币一样）的阵容，估算分和真打人机阵容
    if which=="现在":
        B=enc([bots[i]["lineup"] for i in rng.choice(len(bots),400,replace=False)]); real=np.asarray(E.cross(X,B)).mean(1)
        W=np.array([worth([[u,e or ""] for u,e in l]) for l in L]); rk=lambda v:v.argsort().argsort()/(len(v)-1)
        rw,rr,rm=rk(W),rk(real),rk(M@x)
        print("   估算排位/对人机真胜率排位(0–1)"," ".join(f"{A.FINE[i]} {x[f==i]@rw[f==i]/x[f==i].sum():.2f}/{x[f==i]@rr[f==i]/x[f==i].sum():.2f}({x[f==i]@real[f==i]/x[f==i].sum():.0%})" for i in G if x[f==i].sum()>.01))
if which=="现在":
    for lo,hi in((11,15),(16,99)):
        T=[r for r in load("new_c") if r["t"]=="turn" and lo<=r["turn"]<=hi and r["lineup"]]; c=[corr(r["lineup"]) for r in T]
        for r in T: r["route"]=A.route(r)
        K=[z for z,r in zip(c,T) if r["route"]==0]
        print("人机",lo,hi,f"主路腐蚀{len(K)/len(T):.0%} 有任意腐蚀牌{np.mean([n>0 for _,n in c]):.0%} 三张以上{np.mean([n>=3 for _,n in c]):.0%} 主路里占星数{np.mean([z[0] for z in K]):.0%}")
        v=A.fights(T,range(lo,hi+1)); z=[(p if a["route"]==0 else 1-p,a["value"]/max(b["value"],1) if a["route"]==0 else b["value"]/max(a["value"],1)) for a,b,p in v if (a["route"]==0)!=(b["route"]==0)]
        print("   腐蚀对别的",len(z),"场 胜率",f"{np.mean([p for p,_ in z]):.0%}","价值差一成内",len([1 for _,q in z if .9<q<1.1]),f"{np.mean([p for p,q in z if .9<q<1.1]):.0%}")
