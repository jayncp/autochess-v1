# cl.sh <拷贝> <集群目录> 四个一组…：断线重试一次，核对明细
A=/tmp/bot-lab; l=$1; h=$2; shift 2; ssh jayncp_gpu_pro5000 mkdir -p /data/jayncp/$h
for try in 1 2; do (cd $A/$l && CLUSTER_HOME=/data/jayncp/$h ARENA_RATE=0 tools/bots/cluster.sh "$@") > $A/cl_$l.log 2>&1 && break; echo "$l 第 $try 次断了"; sleep 20; done
while [ $# -gt 0 ]; do f=$A/lab/tools/bots/runs/$1.jsonl; n=$(grep -c '"t":"end"' $f 2>/dev/null || echo 0); echo "$1 完成的座位 $n"; shift 4; done; grep -m2 "ERROR\|出错" $A/cl_$l.log
