import sys
import numpy as np
from collections import defaultdict
from autochess_tools.bots.report import load
for run in sys.argv[1:]:
    d=defaultdict(list); [d[r['p']].append(r) for r in load(run) if r['t']=='turn']
    for p,R in d.items():
        o=[]
        for a,b in((4,8),(9,13),(14,99)):
            s=[r for r in R if a<=r['turn']<=b]
            if s: o.append(f"{a}+回合 有空位{np.mean([r['empty']>0 for r in s]):.0%} 有人没装备{np.mean([r['bare']>0 for r in s]):.0%} 剩钱{np.mean([r['left'] for r in s]):.0f} 等级{np.mean([r['level'] for r in s]):.1f} 价值{np.mean([r['value'] for r in s]):.0f} 没做完{np.mean([r['cut'] for r in s]):.1%}")
        print(run,p[:60],' | '.join(o))
