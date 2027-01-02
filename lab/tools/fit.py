import sys,json
import numpy as np
from autochess_tools.bots import estimate as E, calibrate as C
from autochess_tools.data import name
d=np.load(sys.argv[1]); g,W,n,p,b,kind=d['g'],d['W'],d['n'].astype(float),d['p'],d['b'],d['kind']
nb=len(C.BODY); nh=len(E.HITS); LAB=[*C.LABELS,*[f'PLACE{i}' for i in range(7)]]
START=np.r_[C.START,E.PLACE]; m=len(C.START)
first=np.r_[True,g[1:]!=g[:-1]]; at=np.flatnonzero(first)[np.cumsum(first)-1]; var=~first
val=g%3==0; lg=lambda x:np.log(np.clip(x,.03,.97)/(1-np.clip(x,.03,.97)))
def lw(w):
    G,h,bl=np.split(w[:m-3],[nb,nb+nh]); H,B,S=w[m-3:m]; P=w[m:]
    blow=B+S*b[:,:,0].sum(1)/n; cap=H*blow[:,None]
    return np.log(1+(P*cap*np.log1p(b@np.r_[1,G]/cap)).sum(1)+p[:,:nh]@h+blow*(p[:,nh:]@bl))
def fit(q,start,ridge,rounds=14):
    y=lg(W[:,q]); dy=(y-y[at])[var]; c=np.clip(W[:,q],.03,.97); wt=(np.sqrt(c*(1-c)*c[at]*(1-c[at])))[var]*4; tr=~val[var]
    x=np.r_[np.zeros(len(start)),np.log(4.)]; R=np.diag(np.r_[np.full(len(start),ridge),0])*tr.sum()
    def pred(x): u=lw(start*np.exp(x[:-1])); return np.exp(x[-1])*(u-u[at])[var]
    for _ in range(rounds):
        r=pred(x); J=np.column_stack([(pred(x+1e-4*np.eye(len(x))[k])-r)/1e-4 for k in range(len(x))])[tr]; w=wt[tr]*np.minimum(1,1/np.maximum(np.abs(dy-r)[tr],1e-9))
        x+=np.clip(np.linalg.solve(J.T@(w[:,None]*J)+R+1e-9*np.eye(len(x)),J.T@(w*(dy-r)[tr])-R@x),-.3,.3)
    return start*np.exp(x[:-1])
def score(w,q,tag):
    u=lw(w); v=val&var; a=(u-u[at])[v]; t=(W[:,q]-W[at,q])[v]; got=[];best=[]
    for k in np.unique(g[val]):
        s=np.flatnonzero(g==k); j=s[np.argmax(u[s])]; got.append(W[j,q]-W[s[0],q]); best.append(W[s,q].max()-W[s[0],q])
    print(f"{tag} 相关{np.corrcoef(a,t)[0,1]:.2f} 照它挑能涨{np.mean(got):+.1%}（最多{np.mean(best):+.1%}）")
Q=['全部','靠腐蚀','靠集结','靠交战']
for q in range(4): score(START,q,'现在 对'+Q[q])
w0=fit(0,START,.002); score(w0,0,'边际校准 对全部')
out={'all':w0.tolist()}
for q in(1,2,3):
    score(w0,q,'  通用的 对'+Q[q]); w=fit(q,w0,.01); score(w,q,'  专门的 对'+Q[q]); out[Q[q]]=w.tolist()
W4=[w0]+[np.array(out[q]) for q in Q[1:]]
for i,l in enumerate(LAB): print(f"  {l:15}{START[i]:6.2f} → {w0[i]:6.2f} | 专门的是它的几倍 "+" ".join(f"{z[i]/w0[i]:.2f}" for z in W4[1:]))
json.dump({'lab':LAB,**out},open(sys.argv[1]+'.json','w'))
# 每张牌的残差：真涨 - 估涨（换成胜率），看哪些还被看低
u=lw(w0); u1=lw(START); k=np.polyfit((u-u[at])[var],(W[:,0]-W[at,0])[var],1)[0]; k1=np.polyfit((u1-u1[at])[var],(W[:,0]-W[at,0])[var],1)[0]
res=(W[:,0]-W[at,0])-k*(u-u[at]); r1=(W[:,0]-W[at,0])-k1*(u1-u1[at]); z=[(res[kind==c].mean(),r1[kind==c].mean(),c,(kind==c).sum()) for c in np.unique(kind) if (kind==c).sum()>=40 and c not in('','位','装')]; z.sort()
print('被看低',' '.join(f"{name(c)}{a:+.0%}({o:+.0%})" for a,o,c,_ in z[::-1][:14])); print('被看高',' '.join(f"{name(c)}{a:+.0%}({o:+.0%})" for a,o,c,_ in z[:14]))
D={c:(a,o) for a,o,c,_ in z}; print('留意',' '.join(f"{name(c)}{D[c][0]:+.0%}({D[c][1]:+.0%})" for c in('phoenix','vajra_arhat','snow_yak','medusa','petrifying_eye','tiger_king','shaman','dream_mushroom','kunai','ninja','phantom_blade','knight_king') if c in D))
