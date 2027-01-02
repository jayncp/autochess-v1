A=/tmp/bot-lab; cd $A; B="cores=1/core_fond=1.6/looks=1/nerve=0/versus=1.0/table=0.5"; Z="reserve=2/stock_up=1.0"
printf '%s\n' 1 2 3 4 | xargs -P 4 -I{} sh -c "RAYON_NUM_THREADS=1 bash $A/pyn19.sh $A/marg2.py $A/md/g{}.npz {} mS mSr lS" || exit 1
OMP_NUM_THREADS=5 VECLIB_MAXIMUM_THREADS=5 bash $A/pyn19.sh $A/export.py g $A/lab19/scripts/core/bot_table6.json || exit 1
[ -s $A/lab19/scripts/core/bot_table6.json ] || exit 1
T="new:$B/book=2|new:$B/book=6|new:$B/book=6/$Z|new:$B/book=6/versus=0.5|new:$B/book=6/rcores=1/rcore_fond=1.4|new:$B/book=6/table=0.75|new:$B/book=2/$Z|new"
bash $A/cl.sh lab19 autochess-abc gmix "$T" 1600 180001 gS "mind:$B/book=6*8" 300 70001 gSr "mind:$B/book=6/$Z*8" 300 70001 gS2 "mind:$B/book=6*8" 300 71001; echo 第十六批完
bash $A/cl.sh lab18 autochess-abc2 mS2 "mind:$B/book=6*8" 300 71001; echo 对照批完
