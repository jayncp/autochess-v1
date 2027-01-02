A=/tmp/bot-lab; K="cores=1/core_fond=1.6/book=6"
H="mind:$K/looks=1/nerve=0/versus=1.0/table=0.5/style=1/bent=0.15"; M="mind:$K/table=0.25/style=1/bent=0.25/fog=0.5"; E="mind:style=1/bent=0.3/fog=1.0/whim=0.6/picky=1/tidy=5"
bash $A/cl.sh lab23 autochess-abc lvHM "$H*4,$M*4" 150 222001 lvME "$M*4,$E*4" 150 223001 lvHE "$H*4,$E*4" 100 224001 lvMv11 "$M*4,v11:mind*4" 100 225001 lvEbase "$E*4,base*4" 60 226001 lvH "$H*8" 200 227001 lvM "$M*8" 200 227001 lvE "$E*8" 200 227001 lvF "mind:$K/looks=1/nerve=0/versus=1.0/table=0.5*8" 200 227001
bash $A/py.sh $A/pair.py lvHM lvME lvHE lvMv11 lvEbase
for r in lvF lvH lvM lvE; do (RAYON_NUM_THREADS=1 bash $A/pyj.sh $A/vary.py $r >$A/va_$r 2>&1)& done; wait; cat $A/va_lvF $A/va_lvH $A/va_lvM $A/va_lvE; echo 分档二完
