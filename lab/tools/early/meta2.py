import sys; src=open('/tmp/bot-lab/assist/meta.py').read()
src=src.replace('RAYON_NUM_THREADS"]="6"','RAYON_NUM_THREADS"]="3"').replace('pick=sys.argv[1:]','exec(EXTRA); pick=sys.argv[1:]')
EXTRA='''
def put(cid,key=None,val=None,strength=None,clr=None):
    def g(c):
        if c["id"]!=cid: return
        if strength is not None: c["strength"]=strength
        if key: [d.__setitem__(key,val) for d in skills(c) if key in d]
        if clr: c["special_skills"]["clear_skills"]["count"]=clr
    return g
eye=put("petrifying_eye",clr=1); med=[put("medusa",clr=1),put("medusa_awakened",clr=2)]; gen=[put("general","rally",5),put("general_awakened","rally",10)]
tok=lambda r,s=4: put("general_token","rally",r,strength=s)
V.clear(); V.update({"现在":[],"你的方案":[eye,*med,*gen,tok(4)],"令牌改5":[eye,*med,*gen,tok(5)],"令牌4力8":[eye,*med,*gen,tok(4,8)],"美杜莎不动":[eye,*gen,tok(5)],"只动集结":[*gen,tok(4)],"只动清除":[eye,*med],"令牌5狂暴x1.25":[eye,*med,*gen,tok(5),scale("rage",1.25)]})
'''
exec(src)
