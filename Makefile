PROJECT := Inkbar.xcodeproj
XCODE := xcodebuild -project $(PROJECT) -scheme Inkbar -derivedDataPath .build/Xcode
HOST := platform=macOS,arch=$(shell uname -m)
BUNDLE_ID ?= io.github.jvdmce.inkbar
PRODUCT := .build/Xcode/Build/Products/Release/Inkbar.app

.PHONY: build test check verify artwork preview smoke lint
build:
	$(XCODE) -configuration Release -destination '$(HOST)' ONLY_ACTIVE_ARCH=NO PRODUCT_BUNDLE_IDENTIFIER="$(BUNDLE_ID)" -quiet build
	./Tools/verify.sh "$(PRODUCT)" "$(BUNDLE_ID)"
	@printf '\nReady to open\n%s/%s\n' "$(CURDIR)" "$(PRODUCT)"

test:
	$(XCODE) -configuration Debug -destination '$(HOST)' -parallel-testing-enabled NO test

check: test build

smoke:
	./Tools/smoke-test.sh

lint:
	xcrun swift-format lint --strict --recursive Sources Tests Tools

verify:
	./Tools/verify.sh "$(PRODUCT)" "$(BUNDLE_ID)"

artwork:
	mkdir -p .build
	xcrun swiftc -swift-version 6 -O Tools/DrawArtwork.swift -o .build/draw-artwork
	.build/draw-artwork
	iconutil -c icns .build/Inkbar.iconset -o .build/Inkbar.icns
	xcrun swift -swift-version 6 Tools/CompactArtwork.swift

preview:
	./Tools/render-controls.sh
