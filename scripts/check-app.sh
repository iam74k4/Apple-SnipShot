#!/bin/bash
# 出来上がった .app が、配るときの形になっているかを調べる。違うところを全部出してから、失敗で終わる。
#
#   scripts/check-app.sh <.app> <debug か release>
#
# プロファイルの入った .app は、App Store に出すものとして調べる。
set -uo pipefail
export LC_ALL=C

app=${1:?.app を渡してください}
config=${2:?debug か release を渡してください}
plist="$app/Contents/Info.plist"
profile="$app/Contents/embedded.provisionprofile"

# 増やすときは、審査で説明できる理由を docs/app-store.md に書いてから、ここにも足す
entitlements="com.apple.security.app-sandbox
com.apple.security.files.bookmarks.app-scope
com.apple.security.files.user-selected.read-write"

failed=0
ok() { echo "  ok: $1"; }
ng() { echo "  NG: $1" >&2; failed=1; }
stop() { echo "error: $1" >&2; exit 1; }
info() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist" 2>/dev/null; }

case $config in debug|release) ;; *) stop "debug か release を渡してください（${config}）" ;; esac
[ -f "$plist" ] || stop "$app がありません"
[ -f "$profile" ] && config=release
binary="$app/Contents/MacOS/$(info CFBundleExecutable)"
[ -f "$binary" ] || stop "$app に実行ファイルがありません"
echo "$app を $config として調べる"

# 版
version=$(info CFBundleShortVersionString)
build=$(info CFBundleVersion)
if [[ $version =~ ^[0-9]+(\.[0-9]+){1,2}$ && $build =~ ^[1-9][0-9]*$ ]]; then
    ok "版 ${version}（${build}）"
else
    ng "版かビルド番号が正しくない（${version}、${build}）"
fi

# CPU
archs=$(lipo -archs "$binary" 2>/dev/null | tr ' ' '\n' | sed '/^$/d' | sort | xargs)
if [ -z "$archs" ]; then
    ng "実行ファイルの CPU を読めない"
elif [ "$config" = release ] && [ "$archs" != "arm64 x86_64" ]; then
    ng "CPU が2つそろっていない（${archs}）"
else
    ok "CPU $archs"
fi

# 記録された SDK の版と、最低の版
sdk=$(xcrun --sdk macosx --show-sdk-version)
minimum=$(info LSMinimumSystemVersion)
for arch in $archs; do
    recorded=$(xcrun vtool -arch "$arch" -show-build "$binary" 2>/dev/null)
    recorded_sdk=$(awk '$1 == "sdk" { print $2 }' <<<"$recorded")
    recorded_minimum=$(awk '$1 == "minos" { print $2 }' <<<"$recorded")
    if [ -n "$sdk" ] && [ "$recorded_sdk" = "$sdk" ]; then
        ok "SDK ${recorded_sdk}（${arch}）"
    else
        ng "記録された SDK の版が、使っている SDK と違う（$arch: ${recorded_sdk}、SDK: ${sdk}）"
    fi
    if [ -n "$minimum" ] && [ "$recorded_minimum" = "$minimum" ]; then
        ok "最低の版 ${recorded_minimum}（${arch}）"
    else
        ng "最低の版が Info.plist と違う（$arch: ${recorded_minimum}、Info.plist: ${minimum}）"
    fi
done

# 署名とエンタイトルメント
if message=$(codesign --verify --strict "$app" 2>&1); then
    ok "署名"
else
    ng "署名が正しくない（${message}）"
fi
signed=$(mktemp)
trap 'rm -f "$signed"' EXIT
codesign --display --entitlements - --xml "$app" 2>/dev/null >"$signed"
value() { /usr/libexec/PlistBuddy -c "Print :$1" "$signed" 2>/dev/null; }
expected=$entitlements
if [ -f "$profile" ]; then
    expected="com.apple.application-identifier
com.apple.developer.team-identifier
$expected"
    team=$(codesign --display --verbose=2 "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')
    if [[ $team =~ ^[A-Z0-9]{10}$ ]] \
        && [ "$(value com.apple.application-identifier)" = "$team.$(info CFBundleIdentifier)" ] \
        && [ "$(value com.apple.developer.team-identifier)" = "$team" ]; then
        ok "application-identifier と team-identifier"
    else
        ng "application-identifier か team-identifier が、署名したチームとバンドル ID に合わない"
    fi
fi
actual=$(plutil -convert xml1 -o - "$signed" 2>/dev/null | sed -n 's/.*<key>\(.*\)<\/key>.*/\1/p' | sort)
if [ "$actual" = "$(sort <<<"$expected")" ]; then
    ok "エンタイトルメントの種類"
else
    ng "エンタイトルメントが決めたものと違う（$(xargs <<<"$actual")）"
fi
for key in $entitlements; do
    [ "$(value "$key")" = true ] || ng "$key が true になっていない"
done

# アイコン。無いまま出すと、アップロードで弾かれる
icon=$(info CFBundleIconFile)
if [ -n "$icon" ] && [ -s "$app/Contents/Resources/${icon%.icns}.icns" ]; then
    ok "アイコン"
else
    ng "アイコンが無い（${icon}）"
fi

# 文言
for language in ja en; do
    strings="$app/Contents/Resources/$language.lproj/Localizable.strings"
    if [ -s "$strings" ] && plutil -lint -s "$strings" >/dev/null; then
        ok "$language.lproj"
    else
        ng "$language.lproj の Localizable.strings が無いか、読めない"
    fi
done

if [ "$config" = release ]; then
    # デバッグ版だけの引数: 設定を消す --reset と、トレイを撮影に写す --capturable。
    # 短い文字列は命令の中に8文字ずつ埋め込まれ、続いた文字としては Intel 側にしか残らない。
    # Intel を外すときは、別の調べ方が要る
    leftover=
    for text in --reset --captur; do
        grep -q -a -F -e "$text" "$binary" && leftover="$leftover $text"
    done
    if [ -z "$leftover" ]; then
        ok "デバッグ版だけの引数が無い"
    else
        ng "デバッグ版だけの引数が残っている（${leftover# }）"
    fi
    # ほかの利用者が読めないファイルがあると、アップロードで弾かれる（90255）
    unreadable=$(find "$app" \( -type f ! -perm -004 -o -type d ! -perm -005 \) -print)
    if [ -z "$unreadable" ]; then
        ok "ファイルの権限"
    else
        ng "ほかの利用者が読めないファイルがある（${unreadable//$'\n'/、}）"
    fi
fi

[ "$failed" = 0 ] || stop "$app は、決めた形になっていません"
