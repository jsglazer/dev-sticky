# dev-sticky local gate.
#   make test     Swift package tests (StickyCore, StickySession) + editor tests in Node
#   make editor   rebuild the vendored editor bundle (needs Node; the output is committed)
#   make project  regenerate DevSticky.xcodeproj from project.yml
#   make build    build the macOS and iOS (simulator) apps without code signing
#   make lint     SwiftLint
#   make check    test + build + lint

.PHONY: test editor project build lint check

test:
	swift test
	cd editor-src && npm ci --no-audit --no-fund && npm test

editor:
	cd editor-src && npm ci --no-audit --no-fund && npm run build

project:
	xcodegen generate

build:
	xcodebuild -project DevSticky.xcodeproj -scheme DevSticky -destination 'platform=macOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build
	xcodebuild -project DevSticky.xcodeproj -scheme DevSticky-iOS -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build

lint:
	swiftlint lint

check: test build lint
