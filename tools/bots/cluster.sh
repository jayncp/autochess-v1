#!/usr/bin/env bash
# 竞技场放到集群上跑（大批量的扫描用，单次的成对比较在本机就够）：传项目、导入、跑、取回明细。
# 用法：tools/bots/cluster.sh <名字> <一桌> <局数> [第一个种子]（同 just bot-arena）；进程数 ARENA_PROCS，默认 180
set -euo pipefail
host=jayncp_gpu_pro5000
home=/data/jayncp/autochess-v1
cd "$(dirname "$0")/../.."
# 先在本机每个进程打一局：有报错就不上（报错刷屏会把集群上的进程都堵住）
trial=$(timeout 200 "${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" --headless --path . --script res://cli/bots/arena.gd -- trial "$2" 6 1 2>&1)
if grep -q "SCRIPT ERROR\|没有这种\|出错" <<<"$trial"; then
    grep -m3 -A4 "SCRIPT ERROR\|没有这种\|种子" <<<"$trial" >&2
    exit 1
fi
rsync -a --delete --exclude .git --exclude .godot --exclude build --exclude engine/target --exclude tools/.venv --exclude tools/bots/runs \
    --exclude tools/balance/runs --exclude docs ./ "$host:$home/"
# shellcheck disable=SC2029
ssh -o BatchMode=yes "$host" "cd $home && export HOME=/data/jayncp/tools/home && mkdir -p \$HOME && godot=/data/jayncp/tools/godot \
    && timeout 300 \$godot --headless --path . --import >/dev/null 2>&1; ARENA_PROCS=${ARENA_PROCS:-180} timeout 3600 \$godot --headless --path . \
    --script res://cli/bots/arena.gd -- '$1' '$2' '$3' '${4:-1}' 2>&1 | grep -v '^Godot\|^\$'"
mkdir -p tools/bots/runs
rsync -a "$host:$home/tools/bots/runs/$1.jsonl" tools/bots/runs/
ssh -o BatchMode=yes "$host" "rm -rf $home/tools/bots/runs"
