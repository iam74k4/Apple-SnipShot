#!/bin/bash
# 渡した場所の .app だけを終了させ、終わるのを待つ。ほかの場所にある同じ名前のアプリは止めない。
#
#   scripts/quit-app.sh <.app>        終了させて待つ
#   scripts/quit-app.sh -n <.app>     探すだけ。止めずに番号を出す
set -uo pipefail

list=
[ "${1:-}" = -n ] && { list=1; shift; }
app=${1:?.app を渡してください}
folder=$(cd "$(dirname "$app")" 2>/dev/null && pwd -P) || exit 0
export BINARY="$folder/$(basename "$app")/Contents/MacOS/$(basename "$app" .app)"

# 名前ではなく、実行ファイルの場所の全体が同じものだけを拾う。引数は見ないので、同じ場所を開いている
# エディタやシェルは拾わない。端末から相対パスで起こしたものは見つからない
running() { ps -xww -U "$(id -u)" -o pid=,comm= | awk '{ pid = $1; sub(/^ *[0-9]+ +/, "") } $0 == ENVIRON["BINARY"] { print pid }'; }

pids=$(running)
[ -n "$list" ] && { [ -z "$pids" ] || echo "$pids"; exit 0; }
[ -n "$pids" ] || exit 0

echo "動いている $app を終了させる"
kill $pids 2>/dev/null
for _ in $(seq 50); do
    [ -z "$(running)" ] && exit 0
    sleep 0.2
done
echo "error: $app が10秒たっても終わりません。アプリのメニューから終了して、やり直してください" >&2
exit 1
