"""时机的搭配：主时机 + 副时机（副的贡献有主的三成就算搭了），占比、实战胜率、交战次数"""
import sys
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=60; N=list(S.TIMES); G=len(S.GAINS)
T=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(sys.argv[1:]) for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]
def kind(r):
    d=np.maximum(r['drop'][G:G+3],0); o=np.argsort(-d)
    if d[o[0]]<S.SLIM: return '数值'
    k=[N[o[0]]]+[N[i] for i in o[1:] if d[i]>=.3*d[o[0]] and d[i]>=S.SLIM]
    return '纯'+k[0] if len(k)==1 else '+'.join(sorted(k,key=N.index))
for lab in S.STAGES:
    s=S.classify([r for r in T if r['turn'] in S.STAGES[lab]],ab,np.random.default_rng(3)); w=defaultdict(list); m=defaultdict(list); e=defaultdict(list); g=defaultdict(list)
    for r in s: r['k']=kind(r)
    for a,b,p in AS.fights(s,S.STAGES[lab]):
        if not .9<a['value']/max(b['value'],1)<1.1: continue
        for x,y,z in((a,b,p),(b,a,1-p)):
            if x['k']!=y['k']:
                w[x['k']].append(z); m[x['k'],'入场' if '入场' in y['k'] and '交战' not in y['k'] else '交战' if '交战' in y['k'] and '入场' not in y['k'] else '别的'].append(z); e[x['k'],z>.5].append(x['engages'])
                if '战前' in x['k']: g['纯' if x['k'][0]=='纯' else '搭配',x['gain'][0]].append(z)
    n=len(s); print('==',lab)
    for k,c in Counter(r['k'] for r in s).most_common(9): print(f"  {k} 占{c/n:.0%} 胜{np.mean(w[k]) if w[k] else float('nan'):.0%}({len(w[k])}) 打入场{np.mean(m[k,'入场']) if m[k,'入场'] else float('nan'):.0%} 打交战{np.mean(m[k,'交战']) if m[k,'交战'] else float('nan'):.0%} 交战次数 赢时{np.mean(e[k,True]) if e[k,True] else float('nan'):.1f}/输时{np.mean(e[k,False]) if e[k,False] else float('nan'):.1f}")
    print('  带战前的，纯/搭配 各收益胜率',' '.join(f"{q} {np.mean(g['纯',q]) if g['纯',q] else float('nan'):.0%}({len(g['纯',q])})/{np.mean(g['搭配',q]):.0%}({len(g['搭配',q])})" for q in('集结','振奋','腐蚀','防守','协战','清除') if g['搭配',q]))
