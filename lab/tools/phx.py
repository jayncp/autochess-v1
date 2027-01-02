import numpy as np
from autochess_tools.bots.report import base,load,CARDS
from autochess_tools.bots.estimate import worth
from autochess_tools.data import name,REPO
from autochess_tools.bots import assist as A
from autochess_engine import Engine
E=Engine(str(REPO/"data/cards.json"),(REPO/"data/awakened.json").read_text()); ix={c:i for i,c in enumerate(E.ids())}
def enc(Z):
    X=np.full((len(Z),7,2),-1,np.int32)
    for i,l in enumerate(Z):
        for k,(u,e) in enumerate(l): X[i,k]=ix[u],ix.get(e or "",-1)
    return X
T=[r for r in load("oB16") if r["t"]=="turn" and r["turn"]>=14 and r["lineup"] and all(c=="" or c in ix for u in r["lineup"] for c in u)]
for r in T: r["route"]=A.route(r); r["f"]=A.FINE[A.fine(r)]
rng=np.random.default_rng(3); pk=lambda S,n:[S[i] for i in rng.choice(len(S),min(n,len(S)),replace=False)]
me=pk([r["lineup"] for r in T if any(base(u)=="tiger_king" for u,_ in r["lineup"]) and not any(base(u)=="phoenix" for u,_ in r["lineup"])],160)
foes={"全部":enc([r["lineup"] for r in pk(T,200)]),"集结":enc([r["lineup"] for r in pk([r for r in T if r["f"]=="集结"],200)]),"腐蚀":enc([r["lineup"] for r in pk([r for r in T if r["f"]=="腐蚀"],200)])}
b={k:np.asarray(E.cross(enc(me),F)).mean(1) for k,F in foes.items()}; w0=np.array([worth(l) for l in me])
print("有虎王的阵容",len(me),"原样胜率",{k:f"{v.mean():.0%}" for k,v in b.items()})
print("换进一张（接原装备，换谁、放哪取最好）：真打 全部/集结/腐蚀 的变化；估算最好能涨多少")
out=[]
for c in("phoenix","medusa","erlang","monkey_king","knight_king","white_wolf_king","king_cobra","nine_tailed_fox","snow_yak","vajra_arhat","griffin_knight","general","phantom_blade"):
    g={k:[] for k in foes}; est=[]
    for i,l in enumerate(me):
        opt=[]
        for k in range(len(l)):
            if base(l[k][0])=="tiger_king" or l[k][0].endswith("_awakened"): continue
            rest=[u for j,u in enumerate(l) if j!=k]
            for at in range(len(l)): opt.append([*rest[:at],[c,l[k][1]],*rest[at:]])
        if not opt: continue
        X=enc(opt); est.append(max(worth(o) for o in opt[::1])/w0[i]-1)
        for k,F in foes.items():
            v=np.asarray(E.cross(X,F[:100])).mean(1); j=int(v.argmax()); g[k].append(np.asarray(E.cross(X[j:j+1],F[100:])).mean()-np.asarray(E.cross(enc([l]),F[100:])).mean())
    out.append((np.mean(g["全部"]),c,g,np.mean(est)))
for m,c,g,e in sorted(out,reverse=True): print(f"{CARDS[c]['star']}★{name(c)} "+" ".join(f"{k}{np.mean(v):+.0%}" for k,v in g.items())+f" 估算{e:+.0%}")
