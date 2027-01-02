import sys,json,glob
import numpy as np
from autochess_tools.bots import estimate as E, calibrate as C
from autochess_tools.bots.report import CARDS
from autochess_tools.data import name
R=sys.argv[1]; fs=[np.load(f) for f in sorted(glob.glob(f'/tmp/bot-lab/md/{R}?.npz'))]; cat=lambda k:np.concatenate([f[k] for f in fs])
g,st,W,n,p,b,X=cat('g'),cat('k'),cat('W'),cat('n').astype(float),cat('p'),cat('b'),cat('X').astype(int); ids=[str(x) for x in fs[0]['ids']]
B=[i.removesuffix('_awakened') for i in ids]; cards=sorted({x for x in B if x in CARDS}); ci={c:i for i,c in enumerate(cards)}; ic=np.array([ci.get(x,-1) for x in B]+[-1]); aw=np.array([x.endswith('_awakened') for x in ids]+[False]); nc=len(cards)
first=np.r_[True,g[1:]!=g[:-1]]; at=np.flatnonzero(first)[np.cumsum(first)-1]; val=g%4==0
nb,nh,m=len(C.BODY),len(E.HITS),len(C.START)
def lw(w):
    G,h,bl=np.split(w[:m-3],[nb,nb+nh]); H,Bb,S=w[m-3:m]; blow=Bb+S*b[:,:,0].sum(1)/n; cap=H*blow[:,None]
    return np.log(1+(np.array(E.PLACE)*cap*np.log1p(b@np.r_[1,G]/cap)).sum(1)+p[:,:nh]@h+blow*(p[:,nh:]@bl))
u=lw(C.START); lg=lambda x:np.log(np.clip(x,.03,.97)/(1-np.clip(x,.03,.97)))
CORE=['tiger_king','phoenix','knight_king','shaman','dream_mushroom','hydra','yum_kaax','erlang','tiger_tail_whip','holy_grail','golden_serpent_head','phantom_blade','arbiter','medusa','petrifying_eye','holy_chanter','chanter','yao_bikuni','snow_yak','vajra_arhat','archdruid','elf_empress']
CORE=[c for c in CORE if c in ci]; K=len(CORE)
ch=ic[X[:,:,0]]; eq=ic[X[:,:,1]]; aww=aw[X[:,:,0]]; N=len(g); pos=np.array([0,1,1,2,2,3,3])
def block(rows,sets):
    out=[]; r=np.arange(len(rows)); c,e,a=ch[rows],eq[rows],aww[rows]
    def add(M,idx,ok): np.add.at(M,(np.broadcast_to(r[:,None],idx.shape)[ok],idx[ok]),1)
    if 'card' in sets:
        M=np.zeros((len(rows),nc*2),np.float32); add(M,c,c>=0); add(M,e,e>=0); add(M,c+nc,(c>=0)&a); out.append(M)
    if 'pos' in sets:
        M=np.zeros((len(rows),nc*4),np.float32); P=np.broadcast_to(pos,c.shape); add(M,c*4+P,c>=0); add(M,e*4+P,e>=0); out.append(M)
    if 'stage' in sets:
        M=np.zeros((len(rows),nc*3),np.float32); s=np.broadcast_to(np.minimum(st[rows],2)[:,None],c.shape); add(M,c*3+s,c>=0); add(M,e*3+s,e>=0); out.append(M)
    if 'pair' in sets:
        M=np.zeros((len(rows),K*nc*2),np.float32)
        for k,q in enumerate(CORE):
            hit=(c==ci[q])|(e==ci[q]); has=hit.any(1); w=np.where(has,hit.argmax(1),-1)
            for z in(c,e):
                back=np.arange(7)[None]>w[:,None]; ok=has[:,None]&(z>=0)&(z!=ci[q]); add(M,k*nc*2+z*2+back,ok)
        out.append(M)
    return np.concatenate(out,1)
def solve(sets,y,off,ridge,mask):
    rows=np.flatnonzero(~first&mask); F=None
    for i in range(0,len(rows),6000):
        r=rows[i:i+6000]; J=block(r,sets)-block(at[r],sets)
        if off is not None: J=np.c_[off[r]-off[at[r]],J]
        w=(np.clip(W[r,0],.03,.97)*(1-np.clip(W[r,0],.03,.97)))*4; d=y[r]-y[at[r]]
        if F is None: F=np.zeros((J.shape[1],)*2); v=np.zeros(J.shape[1])
        F+=J.T@(w[:,None]*J); v+=J.T@(w*d)
    F[np.diag_indices_from(F)]+=np.r_[1e-6 if off is not None else ridge,np.full(len(v)-1,ridge)]
    return np.linalg.solve(F,v)
def pred(x,sets,off):
    out=np.zeros(N)
    for i in range(0,N,8000):
        r=np.arange(i,min(N,i+8000)); J=block(r,sets); J=np.c_[off[r],J] if off is not None else J; out[r]=J@x
    return out
vg=np.flatnonzero(first&val)
def score(z,q,tag):
    got=[];best=[]
    end=np.r_[np.flatnonzero(first)[1:],N]; E1=dict(zip(np.flatnonzero(first),end))
    for a in vg: s=slice(a,E1[a]); got.append(W[a+np.argmax(z[s]),q]-W[a,q]); best.append(W[s,q].max()-W[a,q])
    v=val&~first; print(f"{tag}: 相关{np.corrcoef((z-z[at])[v],(W[:,q]-W[at,q])[v])[0,1]:.2f} 挑一次涨{np.mean(got):+.2%}/最多{np.mean(best):+.2%}",flush=True)
if __name__=='__main__':
    print(R,N,'样本',nc,'张',K,'核心'); y=lg(W[:,0]); score(u,0,'现在的估算')
    for sets,r in((('card',),20),(('card','pos'),20),(('card','pos','stage'),20),(('card','pos','pair'),20),(('card','pos','pair'),60)):
        x=solve(sets,y,u,r,~val); z=pred(x,sets,u); score(z,0,'+'.join(sets)+f' r{r}')
    Q=['','靠腐蚀','靠集结','靠交战']
    for q in(1,2,3):
        score(u,q,f'现在的估算 对{Q[q]}'); score(z,q,f'  通用表 对{Q[q]}'); yq=lg(W[:,q])-z
        x2=solve(('card','pos'),yq,None,20,~val); z2=pred(x2,('card','pos'),None); score(z+z2,q,f'  加对手表 对{Q[q]}')
