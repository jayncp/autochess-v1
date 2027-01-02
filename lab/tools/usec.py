import numpy as np
from autochess_tools.bots.report import load,base
from autochess_tools.data import name
for lo,hi in((7,10),(11,15),(16,99)):
    o=[]
    for g in(('hS','hSr','hS2'),('iS','iSr','iS2')):
        H=[{base(c) for u in r['lineup'] for c in u if c} for run in g for r in load(run) if r['t']=='turn' and lo<=r['turn']<=hi and r['lineup']]; o.append(H)
    print(lo,hi,' '.join(f"{name(c)}{np.mean([c in h for h in o[0]]):.0%}→{np.mean([c in h for h in o[1]]):.0%}" for c in('chanter','arbiter','yum_kaax','general','general_token','phantom_blade','holy_grail','knight_king','rafflesia')))
