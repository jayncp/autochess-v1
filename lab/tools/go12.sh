A=/tmp/bot-lab; B="cores=1/core_fond=1.6/looks=1/nerve=0/versus=1.0/table=0.5"
T="new:$B/book=2|new:$B/book=4|new:$B/book=5|new:$B/book=4/rcores=1/rcore_fond=1.4|new:$B/book=5/rcores=1/rcore_fond=1.4|new:$B/book=5/rcores=2/rcore_fond=2|new:$B/book=2/rcores=1/rcore_fond=1.4|new:$B/book=2/versus=0.5"
bash $A/cl.sh lab15 autochess-abc2 tmix12 "$T" 2000 140001 tS5 "mind:$B/book=5*8" 300 70001 tS2 "mind:$B/book=2*8" 300 70001; echo 第十二批完
