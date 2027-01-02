from collections import Counter,defaultdict
from autochess_tools.bots import assist as A
from autochess_tools.bots.report import base,load
from autochess_tools.data import name
import numpy as np
for run in("old_b","new_c"):
    T=[r for r in load(run) if r["t"]=="turn" and r["turn"]>=16 and r["lineup"]]
    for r in T: r["route"]=A.route(r); r["f"]=A.FINE[A.fine(r)]; r["s"]={base(c) for u in r["lineup"] for c in u if c}
    R=[r for r in T if r["f"]=="集结"]; C=Counter(c for r in R for c in r["s"]); O=Counter(c for r in T if r["f"]!="集结" for c in r["s"]); no=len(T)-len(R)
    def rl(c):
        j=str({k:v for k,v in A.card(c).items() if k.startswith("s")}); return "rally" in j
    print(run,len(T),f"集结{len(R)/len(T):.0%}","集结阵容里带集结的牌:","、".join(f"{name(c)}{n/len(R):.0%}({O[c]/no:.0%})" for c,n in C.most_common(60) if rl(c)))
    k=Counter(sum(rl(base(c)) for u in r["lineup"] for c in u if c and base(c) in A.CARDS) for r in R); print("  一套里几张集结牌",{a:f"{b/len(R):.0%}" for a,b in sorted(k.items())})
    for a in("petrifying_eye","medusa"):
        h=[r for r in T if a in r["s"]]; print("  ",name(a),f"{len(h)/len(T):.0%}","路数",{f:f"{n/len(h):.0%}" for f,n in Counter(r["f"] for r in h).most_common(5)},"两张都带",f"{sum({'petrifying_eye','medusa'}<=r['s'] for r in T)/len(T):.0%}","戴在",Counter(name(base(u)) for r in h for u,e in r["lineup"] if e and base(e)==a).most_common(4) if a=="petrifying_eye" else "","站位(从前数)",Counter(i+1 for r in h for i,(u,e) in enumerate(r["lineup"]) if a in(base(u),base(e) if e else "")).most_common(4))
        F=A.fights(T,range(16,99)); w=defaultdict(list)
        for x,y,v in F:
            for p,q,z in((x,y,v),(y,x,1-v)):
                if a in p["s"] and a not in q["s"]: w[q["f"]].append(z)
        print("     带它的对没带的，对方是某路时的胜率",{f:f"{np.mean(v):.0%}/{len(v)}" for f,v in w.items() if len(v)>=40})
