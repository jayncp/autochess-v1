#!/usr/bin/env bash
# 在某一份试验拷贝里跑分析脚本：lab/tools/run.sh <拷贝> <old|half> <脚本.py> [参数 …]
# 拷贝放在 /tmp/bot-lab/<名字>（一份完整的项目，换上 lab/strategy 的策略、lab/cards.json 的改卡）；
# old 是协战减半之前的结算，要先在改规则之前的提交 c2e36c9 上编译一份 Python 绑定，放到 /tmp/bot-lab/assist/old/；half 用现在的。
set -euo pipefail
copy=$1 rule=$2
shift 2
repo=$(cd "$(dirname "$0")/../.." && pwd)
cd "/tmp/bot-lab/$copy/tools"
[ "$rule" = old ] && export PYTHONPATH=/tmp/bot-lab/assist/old:. || export PYTHONPATH=.
exec "$repo/tools/.venv/bin/python" "$@"
