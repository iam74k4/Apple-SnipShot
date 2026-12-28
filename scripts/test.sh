#!/bin/bash
# 自動テストを流す。引数は swift test に渡す。
#
#   scripts/test.sh [--filter <名前> など]
#
# テストの途中でプロセスが終了コード 0 で終わると、swift test は成功を返す。最後まで流れたことを、結果の行で確かめる
set -uo pipefail

log=$(mktemp -t sniptuck-test) || exit 1
trap 'rm -f "$log"' EXIT

swift test "$@" 2>&1 | tee "$log" || exit
grep -q 'Test run with .* passed' "$log" && exit 0
echo "error: テストが途中で終わりました（結果の行がありません）" >&2
exit 1
