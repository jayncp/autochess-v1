import sys
import numpy as np
from collections import defaultdict
from autochess_tools.bots.report import load
for run in sys.argv[1:]:
    d=defaultdict(list); [d[r['p']].append(r['rank']) for r in load(run) if r['t']=='end']
    for p,k in sorted(d.items(),key=lambda kv:np.mean(kv[1])): k=np.array(k); print(run,f"名次{k.mean():.2f} 前四{np.mean(k<=4):.0%} 第一{np.mean(k==1):.1%} 垫底{np.mean(k==8):.0%}",p[:70])
