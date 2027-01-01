#!/usr/bin/env bash
# 把现在的新策略冻结一份当对手：tools/bots/freeze.sh v2 → cli/bots/past/v2_bot.gd、v2_sense.gd，竞技场里写 v2。时间的账（BotClock）共用
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p cli/bots/past
to=cli/bots/past/$1
[ ! -e "${to}_bot.gd" ] || { echo "已经有 $1 了" >&2; exit 1; }
{ echo "## 冻结的旧版 $1（tools/bots/freeze.sh 生成，不改），竞技场里当对手"; sed -e '/^class_name /d' scripts/core/bot_sense.gd; } > "${to}_sense.gd"
{ echo "## 冻结的旧版 $1（tools/bots/freeze.sh 生成，不改），竞技场里当对手"; sed -e '/^class_name /d' -e "s|^extends RunBot|extends RunBot\n\nconst Sense := preload(\"res://${to}_sense.gd\")|" \
    -e 's/BotSense\./Sense./g' -e 's/VersusBot\.//g' scripts/core/versus_bot.gd; } > "${to}_bot.gd"
