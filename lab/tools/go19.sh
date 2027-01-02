A=/tmp/bot-lab; cd $A; B="cores=1/core_fond=1.6/looks=1/nerve=0/versus=1.0/table=0.5"; Z="reserve=2/stock_up=1.0"
printf '%s\n' 1 2 3 4 | xargs -P 4 -I{} sh -c "RAYON_NUM_THREADS=1 bash $A/pyi.sh $A/marg2.py $A/md/i{}.npz {} hS hSr hS2" || exit 1
OMP_NUM_THREADS=5 VECLIB_MAXIMUM_THREADS=5 bash $A/pyi.sh $A/export.py i $A/lab22/scripts/core/bot_table6.json || exit 1
[ -s $A/lab22/scripts/core/bot_table6.json ] || exit 1
T="new:$B/book=2|new:$B/book=6|new:$B/book=6/$Z|new:$B/book=6/versus=0.5|new:$B/book=6/rcores=1/rcore_fond=1.4|new:$B/book=6/table=0.75|new:$B/book=2/$Z|new"
bash $A/cl.sh lab22 autochess-abc imix "$T" 1600 210001 iS "mind:$B/book=6*8" 300 70001 iSr "mind:$B/book=6/$Z*8" 300 70001 iS2 "mind:$B/book=6*8" 300 71001; echo 第十九批完
(RAYON_NUM_THREADS=5 bash $A/pyi.sh $A/split.py iS iSr iS2 >$A/i1 2>&1); bash $A/py.sh $A/use_h.py hS,hSr,hS2 iS,iSr,iS2 >$A/i2 2>&1; echo 分析完
