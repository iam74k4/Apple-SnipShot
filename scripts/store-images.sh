#!/bin/bash
# App Store の画像を、日本語と英語で dist/store-images/{ja,en}/1.png〜6.png に作る（make store-images）。
# 文と配置は scripts/store-images.json、中に置く画面は StoreImageTests がアプリの本物から書き出す。
set -euo pipefail
cd "$(dirname "$0")/.."

output=${1:-dist/store-images}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -O scripts/make-backdrop.swift -o "$work/make-backdrop" & backdrop=$!
swiftc -O scripts/compose-store.swift -o "$work/compose-store" & compose=$!
swift build --build-tests > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
wait "$backdrop"
wait "$compose"

make_images() {
    local language=$1 clock=$2 parts="$work/$1"
    SNIPTUCK_STORE_PARTS="$parts" SNIPTUCK_LANGUAGE="$language" swift test --skip-build --filter StoreImageTests > "$parts.log" 2>&1 || { cat "$parts.log" >&2; return 1; }
    "$work/make-backdrop" "$parts/backdrop.png" 2880 1800 --status-image "$parts/glyph.png" --clock "$clock" > /dev/null
    "$work/make-backdrop" "$parts/backdrop-open.png" 2880 1800 --status-image "$parts/glyph.png" --status-selected --clock "$clock" > /dev/null
    "$work/compose-store" scripts/store-images.json "$language" "$parts" "$output/$language"
}
make_images ja "11月7日(土) 9:41" & japanese=$!
make_images en "Sat Nov 7 9:41 AM" & english=$!
wait "$japanese"
wait "$english"
