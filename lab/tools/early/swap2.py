import sys,json,tempfile
from autochess_tools.bots import swap as S
from autochess_tools.bots.report import CARDS
from autochess_engine import Engine as E0
def variant(text):
    cid,_,ch=text.partition(":"); out=json.loads(json.dumps(CARDS[cid]))
    for p in ch.split(","):
        k,v=p.split("="); v=int(v)
        if k=="strength": out[k]=v
        elif k=="clear": out["special_skills"]["clear_skills"]["count"]=v
        else:
            for s in("skills_1","skills_2"):
                if isinstance(out.get(s),dict) and k in out[s]: out[s][k]=v
    return out|{"id":text,"no":9000+hash(text)%900}
S.variant=variant
S.main()
