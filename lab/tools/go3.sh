run(){ l=$1; h=$2; shift 2; cd /tmp/bot-lab/$l && CLUSTER_HOME=/data/jayncp/$h ARENA_RATE=0 tools/bots/cluster.sh "$@" > /tmp/bot-lab/go3_$l.log 2>&1 || echo "$l 失败"; }
run lab autochess-abc oB16 "mind:cores=1/core_fond=1.6*8" 300 70001 oB16vs "mind:cores=1/core_fond=1.6*4,mind*4" 300 86001
run lab2 autochess-abc2 nB16 "mind:cores=1/core_fond=1.6*8" 300 70001 nB16vs "mind:cores=1/core_fond=1.6*4,mind*4" 300 86001
run lab3 autochess-abc3 oB16tok "mind:cores=1/core_fond=1.6*8" 300 70001
run lab4 autochess-abc4 oB16user "mind:cores=1/core_fond=1.6*8" 300 70001
run lab5 autochess-abc5 nB16user "mind:cores=1/core_fond=1.6*8" 300 70001
grep -l "出错\|ERROR" /tmp/bot-lab/go3_*.log; echo 完
