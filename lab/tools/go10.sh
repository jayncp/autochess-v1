A=/tmp/bot-lab; B="cores=1/core_fond=1.6/looks=1/nerve=0/versus=1.0"; Z="reserve=2/stock_up=1.0"
T="new|new:$B/table=0.5|new:$B/table=0.5/$Z|new:$B/table=0.5/book=2|new:$B/table=0.5/book=2/$Z|new:$B/table=0.3/book=2|new:$B/table=0.75/book=2|new:$B/table=0.75/book=2/$Z|new:$B/table=0.5/book=2/versus=0.5|new:$B/table=0.5/book=2/versus=1.5/$Z|new:table=0.5/book=2/looks=1/nerve=0/versus=1.0|new:$B/table=0.5/book=2/twin=0.5"
echo "$T" > $A/mix9; F="mind:$B/table=0.5/book=2"
bash $A/cl.sh lab14 autochess-abc nmix9 "$T" 2400 120001 nS2 "$F*8" 300 70001 nS2r "$F/$Z*8" 300 70001 nS2vsS "$F*4,mind:$B/table=0.5*4" 200 122001
bash $A/cl.sh lab15 autochess-abc2 nS2tok "$F/$Z*8" 300 70001; echo 第十批完
