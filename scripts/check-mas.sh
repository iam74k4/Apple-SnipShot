#!/bin/bash
# App Store に出すものを作る前に、要るものがそろっているかを確かめる。足りないものを全部出して止まる。
# make mas から、MAS_IDENTITY・MAS_INSTALLER_IDENTITY・TEAM_ID・PROVISION_PROFILE を受け取る。
set -uo pipefail
cd "$(dirname "$0")/.."

failed=0
missing() { echo "  - $1" >&2; failed=1; }

# 署名に使う証明書。鍵束の中身は表示しない。
# grep -q につなぐと、書き出しの途中で切れて「無い」になることがあるので、先に全部受け取る
identities=$(security find-identity -v 2>/dev/null)
identity() {
    local variable=$1 value=$2 example=$3
    if [ -z "$value" ]; then
        missing "$variable を渡してください（例: \"$example: 名前 (TEAMID)\"）"
    elif [[ $identities != *"$value"* ]]; then
        missing "$variable に渡した証明書が、この Mac の鍵束に無いか、期限が切れています"
    fi
}
identity MAS_IDENTITY "${MAS_IDENTITY:-}" "Apple Distribution"
identity MAS_INSTALLER_IDENTITY "${MAS_INSTALLER_IDENTITY:-}" "3rd Party Mac Developer Installer"

if [ -n "${MAS_IDENTITY:-}" ] && [ -z "${TEAM_ID:-}" ]; then
    missing "チーム ID を MAS_IDENTITY の末尾の括弧から読めません。TEAM_ID=<TEAMID> を渡してください"
fi

if [ -z "${PROVISION_PROFILE:-}" ]; then
    missing "PROVISION_PROFILE に、Mac App Store 用のプロビジョニングプロファイルの場所を渡してください"
elif [ ! -s "$PROVISION_PROFILE" ]; then
    missing "PROVISION_PROFILE のファイルがありません（${PROVISION_PROFILE}）"
fi

# 提出に要る2つのページ。空のまま出すと、アプリの中のリンクも開かない
app_info=Sources/SnipTuck/AppInfo.swift
if [ ! -f "$app_info" ]; then
    missing "$app_info がありません。supportURL と privacyURL を書いてください"
else
    for name in supportURL privacyURL; do
        grep -Eq "^ *static let $name = \"https://[^\"]+\"" "$app_info" \
            || missing "$app_info の $name が空です。公開したページの https:// の場所を書いてください"
    done
fi

if [ "$failed" != 0 ]; then
    echo "error: App Store に出すものを作れません。上の足りないものをそろえてください（docs/app-store.md）" >&2
    exit 1
fi
