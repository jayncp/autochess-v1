#!/usr/bin/env bash
# 竞技场放到集群上跑（大批量的扫描用，单次的成对比较在本机就够）：传项目、导入、跑、取回明细。
# 用法：tools/bots/cluster.sh <名字> <一桌> <局数> <第一个种子> [再来一批的四个 …]（同 just bot-arena）；几批分着用 180 个进程同时跑
set -euo pipefail
host=jayncp_gpu_pro5000
home=${CLUSTER_HOME:-/data/jayncp/autochess-v1}
cd "$(dirname "$0")/../.."
[ $# -ge 4 ] && [ $(($# % 4)) -eq 0 ] || { echo "要四个一组：<名字> <一桌> <局数> <第一个种子>" >&2; exit 1; }
# 先在本机每种桌打一局（同时 5 个）：有报错就不上（报错刷屏会把集群上的进程都堵住）
trials=$(mktemp -d)
trap 'rm -rf "$trials"' EXIT
batches=("$@")
total=180
together=$(($# / 4 < 6 ? $# / 4 : 6))
for ((i = 0; i < $#; i += 4)); do printf '%s\0%s\0' "$i" "${batches[i + 1]}"; done \
    | xargs -0 -n 2 -P 5 sh -c 'timeout 100 "$0" --headless --path . --script res://cli/bots/arena.gd -- "trial$2" "$3" 1 1 >"$1/$2" 2>&1 || true' \
        "${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" "$trials"
rm -f tools/bots/runs/trial*
if grep -hq "SCRIPT ERROR\|没有这种\|不对\|出错" "$trials"/*; then
    grep -h -m3 -A4 "SCRIPT ERROR\|没有这种\|不对\|种子" "$trials"/* | head -20 >&2
    exit 1
fi
rsync -a --delete --exclude .git --exclude .godot --exclude build --exclude engine/target --exclude tools/.venv --exclude tools/bots/runs \
    --exclude tools/balance/runs --exclude docs ./ "$host:$home/"
# shellcheck disable=SC2029
ssh -o BatchMode=yes "$host" "cd $home && export HOME=/data/jayncp/tools/home && mkdir -p \$HOME && godot=/data/jayncp/tools/godot \
    && timeout 300 \$godot --headless --path . --import >/dev/null 2>&1; export ARENA_PROCS=$((total / together)) ARENA_RATE=${ARENA_RATE:-1} ARENA_TRACE=${ARENA_TRACE:-0}; \
    printf '%s\0' $(printf '%q ' "$@") | xargs -0 -n 4 -P $together timeout 3600 \$godot --headless --path . \
    --script res://cli/bots/arena.gd -- 2>&1 | grep -v '^Godot\|^\$'"
mkdir -p tools/bots/runs
rsync -az "$host:$home/tools/bots/runs/" tools/bots/runs/
ssh -o BatchMode=yes "$host" "rm -rf $home/tools/bots/runs"
