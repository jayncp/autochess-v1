"""对照验收线：打法、收益、单张、带不带的胜率、打法之间的胜负。参数：明细"""
import sys
import numpy as np
from collections import Counter,defaultdict
from autochess_tools.bots import styles as S, assist as A
from autochess_tools.bots.report import load,base,strikers,CARDS
from autochess_tools.data import name
ab=S.Ablation(); ENG=('集结','支援','振奋','狂暴','腐蚀','直伤')
for run in sys.argv[1:]:
    R=[r for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; print('##',run)
    for lab,span in S.STAGES.items():
        rows=[r for r in R if r['turn'] in span]; rng=np.random.default_rng(1); s=S.classify(rows,ab,rng); n=len(s)
        st=Counter(r['style'] for r in s); ga=Counter(r['gain'][0] for r in s); en=Counter()
        for r in s:
            d=[r['drop'][S.GAINS.index(g)] for g in ENG]; r['eng']=ENG[int(np.argmax(d))] if max(d)>=S.SLIM else '无'; en[r['eng']]+=1
        sets=[{base(c) for u in r['lineup'] for c in u if c} for r in rows]; C=Counter(c for x in sets for c in x)
        print(f" {lab} 打法约{S.spread(st):.1f}种 ≥3%的{sum(v/n>=.03 for v in st.values())}种 最多 "+'、'.join(f'{k}{v/n:.0%}' for k,v in st.most_common(5))+" | 收益 "+' '.join(f'{k}{v/n:.0%}' for k,v in ga.most_common(6))+" | 只看输出靠什么 "+' '.join(f'{k}{v/n:.0%}' for k,v in en.most_common(6)))
        print("    单张 "+'、'.join(f'{name(c)}{v/len(rows):.0%}' for c,v in C.most_common(8))+f" | 协战0/1/2+ "+'/'.join(f"{np.mean([min(len(strikers(r)),2)==k for r in rows]):.0%}" for k in range(3)))
        w=defaultdict(list); top=[c for c,v in C.items() if v/len(rows)>=.12]
        for a,b,p in A.fights(rows,range(1,99)):
            if not .9<a['value']/max(b['value'],1)<1.1: continue
            x,y=({base(c) for u in r['lineup'] for c in u if c} for r in(a,b))
            for c in top:
                if (c in x)!=(c in y): w[c].append(p if c in x else 1-p)
            m,q=bool(strikers(a)),bool(strikers(b))
            if m!=q: w['协战'].append(p if m else 1-p)
        o=sorted((c for c in w if len(w[c])>=100),key=lambda c:-np.mean(w[c])); print("    带打不带 "+'、'.join(f"{c if c=='协战' else name(c)}{np.mean(w[c]):.0%}({len(w[c])})" for c in o[:7])+(f"；协战{np.mean(w['协战']):.0%}" if w['协战'] else ''))
        # 打法互打：离线，同阶段抽的，按主要收益分
        G=[g for g,v in ga.most_common(7) if v>=40 and g!='数值']
        if len(G)>1:
            E={g:ab.encode([r['lineup'] for r in s if r['gain'][0]==g][:150]) for g in G}; M=np.array([[np.asarray(ab.engine.cross(E[a],E[b])).mean() for b in G] for a in G]); M=(M+1-M.T)/2
            print("    互打 "+'  '.join(f"{a}[{ '／'.join(f'{b}{M[i,j]:.0%}' for j,b in enumerate(G) if i!=j)}]" for i,a in enumerate(G)))
