import json
import numpy as np
from pathlib import Path
from collections import Counter
from autochess_tools.bots.report import load,base,CARDS
star=lambda c:CARDS[base(c)]['star']; val=lambda l:sum(star(u)*(3 if u.endswith('_awakened') else 1)+(star(e) if e else 0) for u,e in l)
ok=lambda l:all(not c or base(c) in CARDS for u in l for c in u)
def show(tag,L,W):
    W=np.array(W)/np.sum(W); f=lambda g:float(np.sum(W*np.array([g(l) for l in L])))
    cs=lambda l:[base(c) for u in l for c in u if c]
    print(tag,f"{len(L)}套 价值{f(val):.0f} 人数{f(len):.1f} 装备{f(lambda l:sum(bool(e) for _,e in l)):.1f}件 觉醒{f(lambda l:sum(u.endswith('_awakened') for u,_ in l)):.1f}张 5★{f(lambda l:sum(star(c)==5 for c in cs(l))):.1f}张 有两张以上相同四五星的{f(lambda l:any(v>1 and star(c)>=4 for c,v in Counter(cs(l)).items())):.0%}")
T=[r['lineup'] for r in load('tS2') if r['t']=='turn' and r['lineup'] and ok(r['lineup'])]; lv=[val(l) for l in T]
for t,v in(('6-5-50',50),('7-5-66',66),('7-5-85',85)):
    s=json.loads(Path(f'/tmp/bot-lab/assist/tiers_new/{t}.json').read_text()); L=[([[u,e or ''] for u,e in s['pool'][i]],w) for i,w in s['mix']]; show('均衡',[l for l,_ in L],[w for _,w in L]); z=[l for l,x in zip(T,lv) if abs(x/v-1)<.06]; show('人机',z,[1]*len(z))
