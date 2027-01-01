godot := env("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot")
# 引擎在没有 await 的同步循环里卡死时看门狗无效，外层再加一道超时
limit := "timeout 600"

# 运行游戏
run:
    {{godot}} --path .

# 导出游戏的包到 build/（不进 git）：平台 windows、macos、android；variant 给 dev 是开发版（设置里有开发模式的开关，Windows 另带一个有控制台窗口的 exe），
# 不给是玩家版（没有开发者选项）。文件名带游戏的版本号。要先装和编辑器同一个版本的导出模板
export platform="windows" variant="":
    #!/usr/bin/env bash
    set -euo pipefail
    case "{{platform}}" in
        windows) preset="Windows"; ext="exe" ;;
        macos) preset="macOS"; ext="zip" ;;
        android) preset="Android"; ext="apk" ;;
        *) echo "平台要是 windows、macos 或 android：{{platform}}" >&2; exit 1 ;;
    esac
    case "{{variant}}" in
        "") suffix="" ;;
        dev) preset="$preset Dev"; suffix="-dev" ;;
        *) echo "variant 要是 dev 或不给：{{variant}}" >&2; exit 1 ;;
    esac
    version=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)
    out="build/magicqueue-$version-{{platform}}$suffix.$ext"
    mkdir -p build && touch build/.gdignore
    # Android 的发布包也用编辑器设置里的那份调试密钥签（0.x 版本，见 docs/design/save-data.md）；可以用环境变量换
    export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-$HOME/.android/debug.keystore}"
    export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-androiddebugkey}"
    export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-android}"
    {{godot}} --headless --path . --export-release "$preset" "$out" 2>&1 | grep -v -e savepack -e '^ADDING: '
    ls -lh "$out"

# 在电脑上按手机的样子运行：窗口是手机的比例（2376 × 1080 缩小一半，可以给别的大小），按手机操作（鼠标模拟触摸，长按快看），模拟安全区
run-phone size="1188x540":
    {{godot}} --path . --resolution {{size}} -- --phone

# 全部测试：Godot 的（数据、阵容码、对局状态和冒险模式的逻辑、战斗用例和单元测试、存档、回放检查、冒烟流程，各文件见 tests/README.md），再跑 Rust 版的测试；环境变量 TESTS 给了组名时只跑 Godot 的那几组
test:
    {{limit}} {{godot}} --headless --path . --script res://tests/run_tests.gd
    [ -n "${TESTS:-}" ] || just rs-test

# 用当前引擎重录规则用例的期望值，并列出变化
record:
    {{limit}} {{godot}} --headless --path . --script res://tests/tools/record_cases.gd

# 重新生成冒烟用例里的随机对局（卡牌增删后）
gen-random:
    {{limit}} {{godot}} --headless --path . --script res://tests/tools/gen_random_cases.gd

# 枚举关卡的全部解，写入冒烟用例
levels:
    {{limit}} {{godot}} --headless --path . --script res://tests/tools/level_solutions.gd

# 检查关卡：枚举全部摆法，打印解数、通过率和全部解；可指定关卡文件（格式同 data/levels.json）
level-check *file:
    {{limit}} {{godot}} --headless --path . --script res://cli/levels.gd -- {{file}}

# 找摆法：敌方的阵容码、我方的牌（阵容码的写法），把我方所有不同的摆法打一遍（Rust 版），打印能赢的占多少和能赢的摆法；
# --slots N 最多上 N 个角色（可以不全上、装备可以不用），--limit N 最多列几种，用法见 tools/README.md
[positional-arguments]
arrange *args:
    cd tools && uv run python -m autochess_tools.arrange "$@"

# 估算回放时长（1 倍速）：随机对局的平均、中位、P90 和各段落的占比；可指定场数、--stars 1,2 只用这些星级、--awakened 角色都换成觉醒版
replay-time *args:
    {{limit}} {{godot}} --headless --path . --script res://cli/replay_time.gd -- {{args}}

# 多人的回放验证：随机对局每场定位几处，和从头看到尾的比，再量四场满阵容的时长要多久；参数：[场数] [种子]，最后给 cases 改跑规则用例和冒烟用例
versus-replay *args:
    {{limit}} {{godot}} --headless --path . --script res://tests/tools/versus_replay.gd -- {{args}}

# 冒险模式一局的演示：固定的种子，机器人从第 1 回合打到通关或出局，打印每一步（对手、开卡包、买卖、战斗、结算），中途存读一次并核对；
# 参数：[种子] [回合数] [strong（打得过就选强的）] [难度（easy、medium、hard，默认 easy）]
run-demo *args:
    {{limit}} {{godot}} --headless --path . --script res://cli/run_demo.gd -- {{args}}

# 冒险模式的统计：机器人按四种打法（选弱的 / 打得过选强的 × 花钱 / 存钱）各打几百局，打印每个回合的胜率、生命，出局的回合、通关的比例
adventure-stats games="200":
    {{limit}} {{godot}} --headless --path . --script res://cli/adventure_stats.gd -- {{games}}

# 多人一局的演示：几个人机打完一局，打印每回合的配对、拍卖、每场的结果、生命、出局和最后的名次，中途存读一次并逐回合核对，最后把对局记录读回来重演核对；参数：[种子] [人数（8 或 6）]
versus-demo *args:
    {{limit}} {{godot}} --headless --path . --script res://cli/versus_demo.gd -- {{args}}

# 多人的统计：人机打几百局，打印打到第几回合、每个名次出局的回合、一局多少分钟（战斗的时长是假的），每回合结束核对全桌的牌；参数：[局数] [人数]
versus-stats *args:
    {{limit}} {{godot}} --headless --path . --script res://cli/versus_stats.gd -- {{args}}

# 人机的竞技场：几种人机同桌打完整的多人对局，每个座位每个回合一行明细，写到 tools/bots/runs/<名字>.jsonl（不进 git）；一桌写成"人机*几个,…"，
# 如 base*8、base*4,human*4（各一半时同一个种子对调座位打两局）；参数：<名字> <一桌> [局数，默认 64] [第一个种子]。人机见 cli/bots/arena.gd
bot-arena *args:
    {{limit}} {{godot}} --headless --path . --script res://cli/bots/arena.gd -- {{args}}

# 竞技场明细的统计（名次、成对比较、操作和时间的账、阵容的花样、沉默的毛病、随回合的曲线），另写一页曲线 tools/bots/runs/<第一个名字>.html
bot-report *names:
    cd tools && uv run python -m autochess_tools.bots.report {{names}}

# 拿竞技场的胜负校准人机的纸面估算（卡牌、装备的数值改了就重校），只打印，不改文件
bot-calibrate *names:
    cd tools && uv run python -m autochess_tools.bots.calibrate {{names}}

# 事后回看：一局里刷到过的牌最好能凑成什么，和实际凑的差在哪（明细要用 ARENA_TRACE=1 跑；约一分钟）：just bot-hindsight <名字> <回合> [座位数]
bot-hindsight *args:
    cd tools && uv run python -m autochess_tools.bots.hindsight {{args}}

# 多人真的走网络：本机起无头的房主和客户端（真的 WebSocket），先测连接本身，再同时打两局：一局打到出名次，一局中途杀掉客户端、房主再起来；两局的对局记录都读回来重演核对；
# 每个进程用自己的设置和存档目录。会占用端口（46000、46010 起），所以不在 just test 里；参数：[真人数，默认 4] [人数（8 或 6）] [种子]
versus-lan *args:
    #!/usr/bin/env bash
    set -uo pipefail
    timeout 300 {{godot}} --headless --path . --script res://tests/tools/versus_lan.gd -- {{args}}
    code=$?  # 走完了、都对的退出码是 7（脚本出错时 Godot 也是 0）
    [ $code -eq 7 ] || { echo "没过（退出码 ${code}）" >&2; exit 1; }

# 多人的线上联机：本机起中转服务 game-bridge，自己发体验码，无头的房主和客户端经过它打完两局（直连、每一帧晚 150 毫秒，同时打），中途杀掉一个客户端、
# 一个客户端换网络（带 old 回来）、房主换网络（resume）各一次，对局记录读回来重演核对。会占用端口 46190、46191，不在 just test 里；
# 参数：[真人数，默认 4] [人数（8 或 6），默认 6] [种子]；game-bridge 的可执行文件用环境变量 GAME_BRIDGE 给，默认找 ../game-bridge/target/release/game-bridge
versus-relay *args:
    #!/usr/bin/env bash
    set -uo pipefail
    export GAME_BRIDGE="${GAME_BRIDGE:-$PWD/../game-bridge/target/release/game-bridge}"
    if [ ! -x "$GAME_BRIDGE" ]; then
        echo "没有 game-bridge：$GAME_BRIDGE" >&2
        echo "到它的仓库里编一个（要有 Rust）：cd ../game-bridge && cargo build --release；放在别处的用环境变量 GAME_BRIDGE 给路径" >&2
        exit 1
    fi
    timeout 300 {{godot}} --headless --path . --script res://tests/tools/versus_relay.gd -- {{args}}
    code=$?  # 走完了、都对的退出码是 7（脚本出错时 Godot 也是 0）
    [ $code -eq 7 ] || { echo "没过（退出码 ${code}）" >&2; exit 1; }

# 冒险模式的对局记录（.json.gz 或正在打的 current.json）：打印概要；版本和数据指纹都和现在一样时重演一遍，每回合核对，对不上报是第几回合
run-record file:
    {{limit}} {{godot}} --headless --path . --script res://cli/run_record.gd -- "{{invocation_directory()}}" "{{file}}"

# 多人的对局记录（.json.gz 或正在打的 current.json）：打印概要（每回合的配对、拍卖、结果、生命、名次、各座位几步）；版本和数据指纹都和现在一样时
# 重演一遍，每回合核对，对不上报是第几回合、哪个座位
versus-record file:
    {{limit}} {{godot}} --headless --path . --script res://cli/versus_record.gd -- "{{invocation_directory()}}" "{{file}}"

# 构造对局（调试）：按脚本（写法见 scripts/core/run_build.gd 的开头，tests/builds/ 有几份）跑一局，写成一份对局记录放进玩家的对局记录目录、
# 标上"留着"，打印文件的位置和每个回合的概要；哪一步没做成就停下，报是第几步、为什么
run-build file:
    {{limit}} {{godot}} --headless --path . --script res://cli/run_build.gd -- "{{invocation_directory()}}" "{{file}}"

# 冒险模式的对手库（data/opponents.json）：按强度分的段和类别列出来，卡名是中文；给了段（强度分取整后的下限）列出这几段的阵容
opponents *args:
    {{limit}} {{godot}} --headless --path . --script res://cli/opponents.gd -- {{args}}

# 批量模拟（Rust 版，多核）：输入 JSONL 每行 {"p1": [...], "p2": [...]}，输出每行一个结果；--cards <文件> 加额外卡牌，--trace 带简要轨迹，--threads N
sim input output *flags: rs-build
    engine/target/release/engine-cli {{input}} {{output}} {{flags}}

# 批量模拟（Godot 版，cli/sim.gd，单进程）：格式同上；--log 带事件日志
sim-godot input output *flags:
    {{limit}} {{godot}} --headless --path . --script res://cli/sim.gd -- {{input}} {{output}} {{flags}}

# Rust 版结算（engine/，含 Python 绑定）：格式和静态检查，警告当错误
rs-check: _cargo
    cd engine && cargo fmt --all --check && cargo clippy --workspace --all-targets --quiet -- -D warnings

# Rust 版结算的测试，含 tests/cases/ 的共用用例
rs-test: _cargo
    cd engine && cargo test --quiet

# 发布构建 Rust 版：命令行 engine/target/release/engine-cli，以及 Python 绑定（装进 tools/.venv；tools 的命令运行时也会自动重新编译）
rs-build: _cargo
    cd engine && cargo build --release --quiet -p autochess-cli
    cd tools && uv sync --inexact --quiet

# 对拍：同一批随机对局（一半机制密集，固定种子）分别用 Godot 和 Rust 跑，逐场比较；默认 100 万场，可加 --seed N
diff-sim count="1000000" *flags: rs-build
    cd tools && uv run python -m autochess_tools.diff_sim {{count}} {{flags}}

# 测速：固定的一批随机对局，Rust 版单线程、多线程和 Godot 版单进程的场/秒
bench: rs-build
    cd tools && uv run python -m autochess_tools.bench

# 检查有没有装 Rust（版本由 engine/rust-toolchain.toml 指定，第一次运行时自动安装）
[private]
_cargo:
    @command -v cargo > /dev/null || { echo "没找到 cargo：Rust 版结算需要先装 rustup（https://rustup.rs），装好后重开终端"; exit 1; }

# 文档的链接检查：docs/ 和各 README、AGENTS.md、PROCESS.md 里的相对链接、锚点和反引号里的仓库内路径，代码里写的 docs/ 路径；
# 存档（接手调查、归档的计划、带时效的报告）里断的单独列出，不算失败
doc-links:
    cd tools && uv run python -m autochess_tools.doc_links

# Python 工具：代码检查和测试（含 Rust 版的 Python 绑定，源码变了 uv 会先重新编译）
tools-check:
    cd tools && uv run ruff check && uv run ruff format --check && uv run ty check && uv run pytest -q

# 数值试验（tools/autochess_tools/balance/<模块>.py）：run 六个阶段的阵容搜索，stage 单个阶段，check 复核一张卡，
# compare 比较两份报告，trend 趋势页，sheet 读写试验表；
# gold 按金币约束的阵容搜索（带卡牌觉醒），gold_trend 它的趋势页；lobby 整局模拟（run 演化、report 出报告、check 定点检查一处数据改动）；
# tiers、trial、pacing、enrich 冒险的对手曲线（各档的均衡阵容、按真实规则打的模拟、一局的节奏、给对手池加阵容）。用法见 tools/README.md
balance module *args:
    cd tools && uv run --group balance python -m autochess_tools.balance.{{module}} {{args}}

# 卡牌觉醒：按觉醒方案（data/awaken-templates.json）写觉醒牌 data/awakened.json，再把各角色觉醒后的数值写进设计表的"觉醒"页
awaken *args:
    cd tools && uv run --group balance python -m autochess_tools.awaken {{args}}

# 卡牌设计表（docs/design/card-workbook.xlsx）：按正式数据重写"角色""装备"两页（备注和新设计留着），按整局模拟的报告重写"出场率"页
workbook *args:
    cd tools && uv run --group balance python -m autochess_tools.workbook {{args}}

# 天赋的实装表（docs/design/talent-workbook.xlsx）：按 data/talents.json 和翻译表整本重写，说明里的数由游戏里的 TalentDB.desc 填（要有 Godot），改了天赋要重跑（测试会核对）
talents:
    cd tools && uv run --group balance python -m autochess_tools.talents

# 天赋的说明按卡面能放的字数过一遍：按选天赋时 PC、手机上天赋卡的大小，列出放不下的（游戏里缩小了字号）和正好占满的（以后加上名字会放不下）
talent-fit:
    {{limit}} {{godot}} --headless --path . --script res://cli/talent_fit.gd

# 经济系统（tools/autochess_tools/economy/<模块>.py）：export 把游戏要用的数写成 data/economy.json 和多人的 data/versus_economy.json，price 给均衡阵容算价格和成型回合，report 做成一页图表。
# 规则在 docs/design/economic-system.xlsx，用法见 tools/README.md
economy module *args:
    cd tools && uv run --group balance python -m autochess_tools.economy.{{module}} {{args}}

# 字体子集化：从 Google Fonts 下载源字体，裁到常用字加翻译表用到的字，写到 assets/fonts/
fonts:
    cd tools && uv run --group art python -m autochess_tools.art.fonts

# 美术素材：图标、卡牌边框和法阵、界面贴图、战斗飘字的饰板、冒险模式的图标和效果牌的卡面、天赋的图标和天赋卡（SVG 渲染成 PNG），之后重建主题
art:
    cd tools && uv run --group art python -m autochess_tools.art.icons
    cd tools && uv run --group art python -m autochess_tools.art.ornaments
    cd tools && uv run --group art python -m autochess_tools.art.ui
    cd tools && uv run --group art python -m autochess_tools.art.fx
    cd tools && uv run --group art python -m autochess_tools.art.adventure
    cd tools && uv run --group art python -m autochess_tools.art.talents
    {{godot}} --headless --path . --import > /dev/null 2>&1
    just theme

# 用 cli/build_theme.gd 重建全局主题 assets/ui/theme.tres 和字体变体 assets/fonts/*.tres
theme:
    {{limit}} {{godot}} --headless --path . --script res://cli/build_theme.gd

# 界面截图：各界面截到指定目录（默认 /tmp/autochess_shots），默认 1920 × 1080，手机用 2376 宽（按样稿模拟安全区，第四个参数 nosafe 不模拟）。需要窗口；
# 环境变量 SHOTS 给了组名（pages、cards、shop、adventure、foe、events、records，全部的见 tests/tools/capture.gd）时只截那一组
shots out="/tmp/autochess_shots" width="1920" height="1080" safe="":
    {{limit}} {{godot}} --audio-driver Dummy --path . --script res://tests/tools/capture.gd -- {{out}} {{width}} {{height}} {{safe}}
