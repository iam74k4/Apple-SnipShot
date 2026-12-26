# ShotTray — SwiftPM の実行ファイルから .app を組み立てる（Xcode プロジェクトは使わない）。
#
#   make run      ビルド → .app → 署名 → 起動（いつもサンドボックスの中で動く）
#   make test     自動テスト
#   make sign     dist/ShotTray.app を作るだけ
#   make mas      Mac App Store に出す .pkg を作る（docs/app-store.md）
#   make clean

APP_NAME := ShotTray
CONFIG   ?= debug
DIST     := dist
APP      := $(DIST)/$(APP_NAME).app
CONTENTS := $(APP)/Contents
PLIST    := /usr/libexec/PlistBuddy

VERSION   := $(shell $(PLIST) -c "Print :CFBundleShortVersionString" bundle/Info.plist)
BUNDLE_ID := $(shell $(PLIST) -c "Print :CFBundleIdentifier" bundle/Info.plist)
# 表示用の版から導く（1.2.3 → 10203）。同じ版を出し直すときは BUILD_NUMBER= で大きい番号を渡す
BUILD_NUMBER ?= $(shell echo "$(VERSION)" | awk -F. '{ printf "%d", ($$1*10000)+($$2*100)+$$3 }')

# 開発の署名。フォルダの許可とログイン項目は署名に結び付くので、Apple Development があれば使う（無ければ ad-hoc）
IDENTITY ?= $(or $(shell security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ { print $$2; exit }'),-)

# Mac App Store の署名
MAS_IDENTITY ?=
MAS_INSTALLER_IDENTITY ?=
PROVISION_PROFILE ?=
TEAM_ID ?= $(shell echo "$(MAS_IDENTITY)" | sed -n 's/.*(\([A-Z0-9]*\))$$/\1/p')
MAS_ENTITLEMENTS := $(DIST)/mas.entitlements
PKG := $(DIST)/$(APP_NAME)-$(VERSION).pkg

.PHONY: build test icon bundle sign run mas check-mas clean
.NOTPARALLEL:

build:
	swift build -c $(CONFIG)

test:
	swift test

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
	@cp "$$(swift build -c $(CONFIG) --show-bin-path)/$(APP_NAME)" "$(CONTENTS)/MacOS/$(APP_NAME)"
	@printf 'APPL????' > "$(CONTENTS)/PkgInfo"

sign: bundle
	@codesign --force --sign "$(IDENTITY)" --entitlements bundle/$(APP_NAME).entitlements "$(APP)"
	@codesign --verify --strict "$(APP)"
	@codesign --display --entitlements - "$(APP)" 2>/dev/null | grep -q app-sandbox || { echo "error: サンドボックスが付いていません"; exit 1; }
	@echo "$(APP) ($(VERSION), $(BUILD_NUMBER))"

run: sign
	@open "$(APP)"

check-mas:
	@test -n "$(MAS_IDENTITY)" -a -n "$(MAS_INSTALLER_IDENTITY)" -a -n "$(TEAM_ID)" || { echo "error: MAS_IDENTITY と MAS_INSTALLER_IDENTITY を渡してください（docs/app-store.md）"; exit 1; }
	@test -f "$(PROVISION_PROFILE)" || { echo "error: PROVISION_PROFILE が見つかりません（docs/app-store.md）"; exit 1; }

mas: check-mas
	@$(MAKE) bundle CONFIG=release BUILD_NUMBER=$(BUILD_NUMBER)
	@cp "$(PROVISION_PROFILE)" "$(CONTENTS)/embedded.provisionprofile"
	@xattr -cr "$(APP)"
	@cp bundle/$(APP_NAME).entitlements "$(MAS_ENTITLEMENTS)"
	@$(PLIST) -c "Add :com.apple.application-identifier string $(TEAM_ID).$(BUNDLE_ID)" \
		-c "Add :com.apple.developer.team-identifier string $(TEAM_ID)" "$(MAS_ENTITLEMENTS)"
	@codesign --force --timestamp --sign "$(MAS_IDENTITY)" --entitlements "$(MAS_ENTITLEMENTS)" "$(APP)"
	@codesign --verify --strict "$(APP)"
	@productbuild --component "$(APP)" /Applications --sign "$(MAS_INSTALLER_IDENTITY)" "$(PKG)"
	@echo "提出物: $(PKG)"

clean:
	@rm -rf .build "$(DIST)" bundle/icon
