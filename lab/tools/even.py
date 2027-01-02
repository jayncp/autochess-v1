"""主要收益互打，只算价值差一成以内的配对；带抗腐蚀牌的单独看"""
import sys
import numpy as np
from collections import Counter
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base
ab=S.Ablation()
for run in sys.argv[1:]:
    R=[r for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]
    for lab in('11–15','16 起'):
        S.SAMPLE=3000; s=S.classify([r for r in R if r['turn'] in S.STAGES[lab]],ab,np.random.default_rng(2)); ga=Counter(r['gain'][0] for r in s); G=[g for g,v in ga.most_common(6) if v>=60]
        V={g:np.array([r['value'] for r in s if r['gain'][0]==g][:400]) for g in G}; E={g:ab.encode([r['lineup'] for r in s if r['gain'][0]==g][:400]) for g in G}
        print('##',run,lab,'平均价值',' '.join(f"{g}{V[g].mean():.0f}" for g in G))
        al=[]
        for a in G:
            o=[]
            for b in G:
                if a==b: continue
                m=np.asarray(ab.engine.cross(E[a],E[b])); k=np.abs(np.log(V[a][:,None]/V[b][None]))<.1; o.append((b,m[k].mean()))
            al.append(f"{a}：均{np.mean([x for _,x in o]):.0%} "+'／'.join(f'{b}{x:.0%}' for b,x in o))
        print('   '+'\n   '.join(al))
        tk={'golden_bell','vajra_arhat','medusa','petrifying_eye'}; allE=ab.encode([r['lineup'] for r in s]); val=np.array([r['value'] for r in s]); has=np.array([len(tk&{base(c) for u in r['lineup'] for c in u if c}) for r in s])
        if '腐蚀' in E:
            m=np.asarray(ab.engine.cross(E['腐蚀'],allE)); k=np.abs(np.log(V['腐蚀'][:,None]/val[None]))<.1
            print('   腐蚀打带几张克星的',' '.join(f"{n}张:{m[:,has==n][k[:,has==n]].mean():.0%}(占{(has==n).mean():.0%})" for n in range(4) if (has==n).sum()>30))
