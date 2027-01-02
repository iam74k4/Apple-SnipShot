#!/bin/bash
# 調査用: テストを何度も流し、落ちたら場所を名前に直して出す。引数は回数と、swift test に渡すもの
set -uo pipefail
count=$1; shift; lib=$PWD/.build/where.dylib; log=$PWD/.build/where.log
mkdir -p .build
clang -arch arm64 -arch arm64e -dynamiclib -O0 -o "$lib" scripts/ci-crash/where.c || exit 1
codesign -f -s - "$lib" 2>/dev/null
swift build --build-tests > /dev/null || exit 1
swift=$(xcrun --find swift); bad=0
for i in $(seq 1 "$count"); do
  DYLD_INSERT_LIBRARIES="$lib" "$swift" test --skip-build "$@" > "$log" 2>&1; code=$?
  echo "== $i 回目 終わり方 $code $(grep -c 'WHERE ready' "$log") $(grep -E 'Test run with|signal code' "$log" | tail -1 | cut -c1-140)"
  [ $code = 0 ] && continue
  bad=$((bad + 1)); grep -aE 'recorded an issue|Fatal error|WHERE signal' "$log" | cut -c1-400 | head -20
  grep -a '^WHERE|' "$log" | head -60 | while IFS='|' read -r _ n image base address symbol; do
    name=$(atos -o "$image" -l "$base" "$address" 2>/dev/null | head -1); [ -z "$name" ] || [[ "$name" == 0x* ]] && name=$(echo "$symbol" | xcrun swift-demangle -simplified 2>/dev/null)
    echo "$n $(basename "$image") $name"
  done
  echo "--- 動いていたテスト"; grep -aE '◇ (Test|Passing)' "$log" | tail -6 | cut -c1-200
done
echo "落ちた回数 $bad / $count"; [ $bad = 0 ]
