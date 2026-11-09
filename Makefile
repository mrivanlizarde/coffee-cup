# Coffee Cup build pipeline.
#
#   make dev        build, ad-hoc sign, and open the app (local testing)
#   make install    build, ad-hoc sign, copy to /Applications, and open it
#   make app        build a universal, unsigned .app in build/
#   make release    app + Developer ID sign + notarize app + DMG + notarize DMG → dist/
#
# Release needs two one-time setups on this Mac (see START_HERE.md):
#   1. A "Developer ID Application" certificate in the login keychain.
#   2. Notary credentials stored as a keychain profile:
#        xcrun notarytool store-credentials "$(NOTARY_PROFILE)"

APP_NAME       := Coffee Cup
EXEC           := CoffeeCup
VERSION        := 1.0.0
BUILD_NUMBER   := $(shell git rev-list --count HEAD 2>/dev/null || echo 1)
SIGN_IDENTITY  ?= Developer ID Application
NOTARY_PROFILE ?= coffee-cup-notary

BUILD_DIR := build
DIST_DIR  := dist
APP       := $(BUILD_DIR)/$(APP_NAME).app
CONTENTS  := $(APP)/Contents
# Ask SwiftPM where it put the universal binary. It moved from .build/apple/ to
# .build/out/ in a 2026 toolchain, and a hard-coded path failed on a fresh checkout.
BINARY     = $(shell swift build -c release $(ARCHS) --show-bin-path)/$(EXEC)
ARCHS     := --arch arm64 --arch x86_64
DMG       := $(DIST_DIR)/CoffeeCup-$(VERSION).dmg
ICONSET   := $(BUILD_DIR)/AppIcon.iconset
ICNS      := $(BUILD_DIR)/AppIcon.icns

.PHONY: all dev install app run binary icon sign notarize-app dmg notarize release clean verify

all: app

binary:
	swift build -c release $(ARCHS)

$(ICNS):
	swift scripts/make-icon.swift "$(ICONSET)"
	iconutil -c icns "$(ICONSET)" -o "$(ICNS)"

icon: $(ICNS)

app: binary $(ICNS)
	rm -rf "$(APP)"
	mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources"
	cp "$(BINARY)" "$(CONTENTS)/MacOS/$(EXEC)"
	cp "$(ICNS)" "$(CONTENTS)/Resources/AppIcon.icns"
	sed -e 's/__VERSION__/$(VERSION)/' -e 's/__BUILD__/$(BUILD_NUMBER)/' \
	    Resources/Info.plist > "$(CONTENTS)/Info.plist"
	printf 'APPL????' > "$(CONTENTS)/PkgInfo"
	@echo "Built $(APP)"

# Local testing: ad-hoc signature is enough to run on this Mac.
dev: app
	codesign --force --deep --sign - "$(APP)"
	open "$(APP)"

run: dev

# Install for your own Mac. Launch at Login records the app's path, so it must live in
# /Applications, not build/ (which a new Mac or `make clean` wipes).
install: app
	codesign --force --deep --sign - "$(APP)"
	ditto "$(APP)" "/Applications/$(APP_NAME).app"
	open "/Applications/$(APP_NAME).app"

sign: app
	codesign --force --options runtime --timestamp \
	    --entitlements Resources/CoffeeCup.entitlements \
	    --sign "$(SIGN_IDENTITY)" "$(APP)"
	codesign --verify --deep --strict --verbose=2 "$(APP)"

# Notarize and staple the .app itself before it goes into the DMG. Without this the
# app that lands in /Applications has no ticket of its own, and Gatekeeper must reach
# Apple on first launch (found on the first release, 2026-11-03: the DMG passed, the
# app inside said "does not have a ticket stapled to it").
notarize-app: sign
	rm -f "$(BUILD_DIR)/$(EXEC).zip"
	ditto -c -k --keepParent "$(APP)" "$(BUILD_DIR)/$(EXEC).zip"
	xcrun notarytool submit "$(BUILD_DIR)/$(EXEC).zip" --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "$(APP)"

dmg: notarize-app
	mkdir -p "$(DIST_DIR)" "$(BUILD_DIR)/dmg"
	rm -rf "$(BUILD_DIR)/dmg"/* "$(DMG)"
	cp -R "$(APP)" "$(BUILD_DIR)/dmg/"
	ln -s /Applications "$(BUILD_DIR)/dmg/Applications"
	hdiutil create -volname "$(APP_NAME)" -srcfolder "$(BUILD_DIR)/dmg" \
	    -ov -format UDZO "$(DMG)"
	codesign --force --timestamp --sign "$(SIGN_IDENTITY)" "$(DMG)"
	@echo "Built $(DMG)"

notarize: dmg
	xcrun notarytool submit "$(DMG)" --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "$(DMG)"
	@echo
	@echo "sha256 for the Homebrew cask:"
	@shasum -a 256 "$(DMG)"

release: notarize verify

# Gatekeeper's own opinion of the finished DMG. This is the check that matters.
verify:
	spctl --assess --type open --context context:primary-signature -v "$(DMG)"
	xcrun stapler validate "$(DMG)"

clean:
	rm -rf "$(BUILD_DIR)" "$(DIST_DIR)" .build
