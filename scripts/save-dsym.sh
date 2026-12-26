#!/bin/bash
# クラッシュの記録を関数名に直すための dSYM を zip で残し、実行ファイルと対になっているかを確かめる。
#
#   scripts/save-dsym.sh <.app の中の実行ファイル> <dSYM> <残す .zip>
set -euo pipefail

binary=$1 dsym=$2 zip=$3
[ -d "$dsym" ] || { echo "error: $dsym がありません" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
uuids() { dwarfdump --uuid "$1" | awk '{ print $2, $3 }' | sort; }

# 残した zip から取り出したもので比べる
ditto -c -k --norsrc --keepParent "$dsym" "$work/dsym.zip"
ditto -x -k "$work/dsym.zip" "$work/out"
expected=$(uuids "$binary")
if [ -z "$expected" ] || [ "$expected" != "$(uuids "$work/out/$(basename "$dsym")")" ]; then
    echo "error: dSYM が $binary と対になっていません" >&2
    exit 1
fi
mv -f "$work/dsym.zip" "$zip"
echo "${zip}（$(xargs <<<"$expected")）"
