# SnipTuck — SwiftPM の実行ファイルから .app を組み立てる（Xcode プロジェクトは使わない）。
#
#   make run        ビルド → .app → 署名 → 起動（いつもサンドボックスの中で動く）。動いていれば入れ替える
#   make test       自動テスト
#   make sign       dist/SnipTuck.app を作るだけ。CONFIG=release でリリース版（Apple シリコンと Intel の両方）
#   make check-app  出来上がった .app を調べる。APP=<.app> CONFIG=<debug か release>
#   make mas        Mac App Store に出す .pkg を作る（docs/app-store.md）
#   make store-images  App Store の画像を dist/store-images に作る（docs/store-listing.md）
#   make version / check-version / check-tag / tag   版とタグ（scripts/version.sh。全リポジトリで同じ決まり）
#   make clean

APP_NAME := SnipTuck
CONFIG   ?= debug
DIST     := dist
APP      := $(DIST)/$(APP_NAME).app
CONTENTS := $(APP)/Contents
PLIST    := /usr/libexec/PlistBuddy

VERSION   := $(shell $(PLIST) -c "Print :CFBundleShortVersionString" bundle/Info.plist 2>/dev/null)
BUNDLE_ID := $(shell $(PLIST) -c "Print :CFBundleIdentifier" bundle/Info.plist 2>/dev/null)
# いまの時刻（1970 年からの分）。同じ版を出し直しても、必ず前より大きくなる。:= で一度だけ読み、export で
# 中から呼ぶ make にも同じ番号を渡す（.app と dSYM の番号がずれないようにする）
ifeq ($(origin BUILD_NUMBER), undefined)
BUILD_NUMBER := $(shell scripts/version.sh build-number)
endif
export BUILD_NUMBER

# 使った SDK の版を、実行ファイルに記録する。Swift 6.4 で既定になった組み立て方（swiftbuild）は、最低の版（14.0）を
# SDK の版として書き、macOS がそれを見て古い見た目で描くため。最低の版は、コンパイルと同じ Package.swift から取る。
# 前の組み立て方（CI の古い Xcode）は正しく書く。同じ指定を渡すと、2つの CPU のときにリンクが失敗するので、渡さない。
MIN_MACOS   = $(shell swift package dump-package | plutil -extract platforms.0.version raw -o - -)
SDK_VERSION = $(shell xcrun --sdk macosx --show-sdk-version)
SDK_FLAGS   = $(if $(shell swift build --help | tr -s ' \n' ' ' | grep -o 'default: swiftbuild'),\
	-Xlinker -platform_version -Xlinker macos -Xlinker $(MIN_MACOS) -Xlinker $(SDK_VERSION))
# リリースは Apple シリコンと Intel の両方。デバッグは速さのため、この Mac の CPU だけ
ARCH_FLAGS := $(if $(filter release,$(CONFIG)),--arch arm64 --arch x86_64)
# 置き場所が変わることがあるので、--show-bin-path にも同じものを渡す
SWIFT_FLAGS = -c $(CONFIG) $(ARCH_FLAGS) $(SDK_FLAGS)

# 開発の署名。フォルダの許可とログイン項目は署名に結び付くので、Apple Development があれば使う（無ければ ad-hoc）
IDENTITY ?= $(or $(shell security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ { print $$2; exit }'),-)

# Mac App Store の署名
MAS_IDENTITY ?=
MAS_INSTALLER_IDENTITY ?=
PROVISION_PROFILE ?=
TEAM_ID ?= $(shell echo "$(MAS_IDENTITY)" | sed -n 's/.*(\([A-Z0-9]*\))$$/\1/p')
# 使っている最中の dist/SnipTuck.app を消さないよう、初めから別の場所に組み立てる
MAS_APP := $(DIST)/mas/$(APP_NAME).app
MAS_ENTITLEMENTS := $(DIST)/mas/$(APP_NAME).entitlements
PKG  := $(DIST)/$(APP_NAME)-$(VERSION).pkg
DSYM := $(DIST)/$(APP_NAME)-$(VERSION)-$(BUILD_NUMBER).dSYM.zip

.PHONY: build test store-images icon bundle sign run quit check-app version check-version check-tag tag mas check-mas dsym clean
# 同じ .app を触るので、並べて走らせない。run は、書いた順に進むことも当てにしている
.NOTPARALLEL:

version:
	@scripts/version.sh show

# origin/main の先頭に、版のタグを打つ。ふだんは auto-release.yml が main へのマージで打つ。check-tag は確かめるだけ。YES=1 で確認を省く
check-tag:
	@scripts/version.sh check

tag:
	@scripts/version.sh tag $(if $(filter 1 YES yes,$(YES)),--yes)

# 読めないまま進むと、版の無い提出物や、違う版を記録した実行ファイルができる
check-version:
	@scripts/version.sh files
	@echo "$(VERSION)" | grep -Eq '^[0-9]+(\.[0-9]+){1,2}$$' || { echo "error: bundle/Info.plist の CFBundleShortVersionString を版として読めません（$(VERSION)）"; exit 1; }
	@echo "$(BUILD_NUMBER)" | grep -Eq '^[1-9][0-9]*$$' || { echo "error: BUILD_NUMBER は 1 以上の整数にしてください（$(BUILD_NUMBER)）"; exit 1; }
	@echo "$(MIN_MACOS)" | grep -Eq '^[0-9]+(\.[0-9]+)+$$' || { echo "error: Package.swift から最低の macOS の版を読めません"; exit 1; }
	@echo "$(SDK_VERSION)" | grep -Eq '^[0-9]+(\.[0-9]+)+$$' || { echo "error: macOS の SDK の版を読めません。Xcode を入れて、xcode-select で選んでください"; exit 1; }

build: check-version
	swift build $(SWIFT_FLAGS)

test:
	@scripts/test.sh

store-images:
	@scripts/store-images.sh "$(DIST)/store-images"

icon: bundle/icon/AppIcon.icns

bundle/icon/AppIcon.icns: scripts/make-icon.swift
	@mkdir -p bundle/icon
	@swift scripts/make-icon.swift bundle/icon/AppIcon.iconset
	@iconutil -c icns bundle/icon/AppIcon.iconset -o $@

bundle: build icon
	@rm -rf "$(APP)"
	@mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources"
	@cp bundle/Info.plist "$(CONTENTS)/Info.plist"
	@$(PLIST) -c "Set :CFBundleVersion $(BUILD_NUMBER)" "$(CONTENTS)/Info.plist"
	@cp bundle/icon/AppIcon.icns "$(CONTENTS)/Resources/"
	@cp -R bundle/*.lproj "$(CONTENTS)/Resources/"
	@cp "$$(swift build $(SWIFT_FLAGS) --show-bin-path)/$(APP_NAME)" "$(CONTENTS)/MacOS/$(APP_NAME)"
	@printf 'APPL????' > "$(CONTENTS)/PkgInfo"

sign: bundle
	@codesign --force --sign "$(IDENTITY)" --entitlements bundle/$(APP_NAME).entitlements "$(APP)"
	@scripts/check-app.sh "$(APP)" $(CONFIG)
	@echo "$(APP) ($(VERSION), $(BUILD_NUMBER))"

check-app:
	@scripts/check-app.sh "$(APP)" $(CONFIG)

# open は、動いているアプリを前に出すだけで入れ替えない。組み立てが通ってから、この dist のものだけを終了させる
run: build quit sign
	@open "$(APP)"

quit:
	@scripts/quit-app.sh "$(APP)"

check-mas:
	@MAS_IDENTITY="$(MAS_IDENTITY)" MAS_INSTALLER_IDENTITY="$(MAS_INSTALLER_IDENTITY)" \
		TEAM_ID="$(TEAM_ID)" PROVISION_PROFILE="$(PROVISION_PROFILE)" scripts/check-mas.sh

mas: check-version check-mas
	@# 途中で止まったときに、前の .pkg を今回のものと取り違えない
	@rm -f "$(PKG)"
	@$(MAKE) --no-print-directory bundle CONFIG=release APP="$(MAS_APP)"
	@cp "$(PROVISION_PROFILE)" "$(MAS_APP)/Contents/embedded.provisionprofile"
	@# ダウンロードの印（com.apple.quarantine）が残っていると、アップロードで弾かれる（ITMS-91109）
	@xattr -cr "$(MAS_APP)"
	@# ほかの利用者が読めないファイルがあると、アップロードで弾かれる（90255）
	@chmod 644 "$(MAS_APP)/Contents/embedded.provisionprofile"
	@cp bundle/$(APP_NAME).entitlements "$(MAS_ENTITLEMENTS)"
	@$(PLIST) -c "Add :com.apple.application-identifier string $(TEAM_ID).$(BUNDLE_ID)" \
		-c "Add :com.apple.developer.team-identifier string $(TEAM_ID)" "$(MAS_ENTITLEMENTS)"
	@codesign --force --timestamp --sign "$(MAS_IDENTITY)" --entitlements "$(MAS_ENTITLEMENTS)" "$(MAS_APP)"
	@scripts/check-app.sh "$(MAS_APP)" release
	@$(MAKE) --no-print-directory dsym CONFIG=release APP="$(MAS_APP)"
	@productbuild --component "$(MAS_APP)" /Applications --sign "$(MAS_INSTALLER_IDENTITY)" "$(PKG)"
	@! pkgutil --check-signature "$(PKG)" | grep -q "no signature" || { rm -f "$(PKG)"; echo "error: $(PKG) に署名が付いていません"; exit 1; }
	@echo "提出物: $(PKG)"
	@echo "クラッシュの記録を読むためのもの: $(DSYM)（送ったら dist の外に移す）"
	@scripts/version.sh at-tag || echo "TestFlight で試すだけなら、このまま送ってよい。審査に出すものは、main へマージした後に作り直す"

dsym:
	@scripts/save-dsym.sh "$(CONTENTS)/MacOS/$(APP_NAME)" "$$(swift build $(SWIFT_FLAGS) --show-bin-path)/$(APP_NAME).dSYM" "$(DSYM)"

clean:
	@rm -rf .build "$(DIST)" bundle/icon
