import sys
import numpy as np
from autochess_tools.bots.report import load,base
from autochess_tools.data import name
for lo,hi in((7,10),(11,15),(16,99)):
    o=[]
    for grp in(sys.argv[1].split(','),sys.argv[2].split(',')):
        T=[{base(c) for u in r['lineup'] for c in u if c} for run in grp for r in load(run) if r['t']=='turn' and lo<=r['turn']<=hi and r['lineup']]
        o.append({c:np.mean([c in h for h in T]) for c in('panda_hero','white_wolf_king','nine_tailed_fox','tiger_king','phoenix','holy_grail','knight_king')})
    print(f"{lo}–{hi} 全体出场（上一版→最终版）",' '.join(f"{name(c)}{o[0][c]:.0%}→{o[1][c]:.0%}" for c in o[0]))
