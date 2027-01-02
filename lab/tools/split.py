"""路线再拆细：先看靠什么赚。靠功能（清除、防守、协战、击杀、直伤）的单独放；靠成长的再看时机，第二个时机有主的七成就是双时机。按整段回合的贡献合计归类"""
import sys
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=90; G=len(S.GAINS); TN=list(S.TIMES); GN=list(S.GAINS); GROW=('狂暴','集结','支援','振奋','腐蚀'); gi=[GN.index(g) for g in GROW]; fi=[i for i in range(G) if i not in gi]
R=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(sys.argv[1:]) for r in load(run)]; rank={(r['seed'],r['swap'],r['seat']):r['rank'] for r in R if r['t']=='end'}; T=[r for r in R if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; key=lambda r:(r['seed'],r['swap'],r['seat']); rng=np.random.default_rng(0)
def kind(v):
    g,t=v[:G],v[G:]
    if max(g.max(),t.max())<=0: return '没成型',''
    if g[fi].max()>g[gi].max(): return '靠功能',GN[int(np.argmax(g))]
    o=np.argsort(-t); m=GN[gi[int(np.argmax(g[gi]))]]
    return ('双时机','+'.join(sorted((TN[o[0]],TN[o[1]]),key=TN.index))) if t[o[1]]>=.7*t[o[0]] else (TN[o[0]],m)
for title,lo,hi,bands in(('后期 13 回合起',13,99,((13,15),(16,18),(19,30))),('中期 7–12 回合',7,12,((7,9),(10,12)))):
    acc=defaultdict(lambda:np.zeros(G+3)); rows=[]
    for b in bands:
        s=S.classify([r for r in T if b[0]<=r['turn']<=b[1]],ab,np.random.default_rng(7)); rows+=s
        for r in s: acc[key(r)]+=np.maximum(r['drop'],0)
    K={k:kind(v) for k,v in acc.items()}; n0=len(K); w=defaultdict(list); vs=defaultdict(list)
    for a,b,p in AS.fights(rows,range(lo,hi+1)):
        if .9<a['value']/max(b['value'],1)<1.1:
            for x,y,z in((a,b,p),(b,a,1-p)):
                i,j=K[key(x)],K[key(y)]
                if i[0]!=j[0]: w[i[0]].append(z); vs[i[0],j[0]].append(z)
                if i!=j: w[i].append(z)
    seeds=sorted({k[0] for k in K}); at={s:i for i,s in enumerate(seeds)}; D=rng.integers(0,len(seeds),(1500,len(seeds)))
    def line(nm,ks,ww):
        M=np.zeros((4,len(seeds)))
        for k in ks: x=rank[k]; M[:,at[k[0]]]+=[1,x,x<=4,x==1]
        b=M[:,D].sum(2); q=lambda i:1.96*np.std(b[i]/b[0]); m=M.sum(1)
        print(f"{nm} 占{len(ks)/n0:.0%} 名次{m[1]/m[0]:.2f}±{q(1):.2f} 前四{m[2]/m[0]:.0%}±{q(2):.0%} 第一{m[3]/m[0]:.1%}±{q(3):.1%} 垫底两名{np.mean([rank[k]>=7 for k in ks]):.0%} 同价值胜{np.mean(ww) if ww else float('nan'):.0%}({len(ww)})")
    print('##',title,n0,'人，基准 名次%.2f 前四%.0f%% 第一%.1f%%'%(np.mean([rank[k] for k in K]),100*np.mean([rank[k]<=4 for k in K]),100*np.mean([rank[k]==1 for k in K])))
    M1=('战前','入场','交战','双时机','靠功能','没成型')
    for c in M1:
        ks=[k for k,v in K.items() if v[0]==c]
        if len(ks)<.01*n0: continue
        line('■ '+c,ks,w[c])
        for d,c2 in Counter(K[k][1] for k in ks).most_common(5):
            if c2>=.02*n0: line('    '+c+'·'+d,[k for k in ks if K[k][1]==d],w[c,d])
    print('  互打',' | '.join(f"{a}："+' '.join(f"{b}{np.mean(vs[a,b]):.0%}({len(vs[a,b])})" for b in M1 if a!=b and len(vs[a,b])>=40) for a in M1[:5]))
