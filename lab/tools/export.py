import sys,json
sys.argv=[sys.argv[0],sys.argv[1],*sys.argv[2:]]
exec(open('/tmp/bot-lab/tab.py').read().split("if __name__=='__main__':")[0])
allr=np.ones(N,bool); S3=('card','pos','pair'); y=lg(W[:,0]); x=solve(S3,y,u,60,allr); z=pred(x,S3,u); t=x[1:]
own,awk,ps,pr=t[:nc],t[nc:2*nc],t[2*nc:6*nc].reshape(nc,4),t[6*nc:].reshape(K,nc,2)
freq=np.zeros((nc,)); [np.add.at(freq,c[c>=0],1) for c in(ch[first],eq[first])]
typ=np.array([CARDS[c]['type']=='character' for c in cards])
def table(own,ps):
    M=own[:,None]+ps
    for k in(True,False): M[typ==k]-=(M[typ==k].mean(1)*freq[typ==k]).sum()/freq[typ==k].sum()
    return M
T=table(own,ps); out={'scale':float(x[0]),'cards':{c:[round(float(v),3) for v in T[i]] for i,c in enumerate(cards)},'awake':{c:round(float(awk[i]),3) for i,c in enumerate(cards) if typ[i]},
 'pairs':{q:{c:[round(float(v),3) for v in pr[k,i]] for i,c in enumerate(cards) if np.abs(pr[k,i]).max()>=.02} for k,q in enumerate(CORE)},'versus':{}}
for q,nm in((1,'corrode'),(2,'rally'),(3,'engage')):
    x2=solve(('card','pos'),lg(W[:,q])-z,None,20,allr); out['versus'][nm]={c:[round(float(v),3) for v in row] for c,row in zip(cards,table(x2[:nc],x2[2*nc:6*nc].reshape(nc,4)))}
json.dump(out,open(sys.argv[2],'w'))
print('scale',x[0]); vs=out['versus']['corrode']; o=sorted(vs,key=lambda c:-max(vs[c])); print('对腐蚀最好',[(name(c),max(vs[c])) for c in o[:10]])
for q in('tiger_king','shaman','dream_mushroom','knight_king'):
    if q in out['pairs']: P=out['pairs'][q]; print(name(q),'搭配最好',[(name(c),max(P[c])) for c in sorted(P,key=lambda c:-max(P[c]))[:8]])
