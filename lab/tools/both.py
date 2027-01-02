"""有虎王、玄凤各几张时的实战胜率（价值相近），看凑齐有没有用"""
import sys
import numpy as np
from collections import defaultdict
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import load,base
for run in sys.argv[1:]:
    T=[r for r in load(run) if r['t']=='turn' and r['lineup'] and r['turn']>=13]; w=defaultdict(list)
    for a,b,p in A.fights([dict(r,route=0) for r in T],range(13,99)):
        if not .9<a['value']/max(b['value'],1)<1.1: continue
        for x,z in((a,p),(b,1-p)):
            h={base(c) for u in x['lineup'] for c in u if c}; w['虎王'*('tiger_king' in h)+'玄凤'*('phoenix' in h) or '都没有'].append(z)
    print(run,'13回合起',' '.join(f"{k}{np.mean(v):.0%}({len(v)})" for k,v in w.items()))
