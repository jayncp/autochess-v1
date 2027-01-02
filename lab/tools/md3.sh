A=/tmp/bot-lab; export RAYON_NUM_THREADS=1; sed -n 1p $A/pyt.sh >/dev/null; bash $A/pyt.sh $A/marg3.py $A/md/t$1.npz $1 nS2tok nS2r nS
