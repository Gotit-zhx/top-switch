.PHONY: build test run install release clean

SWIFT_MODULE_CACHE := $(CURDIR)/.build/swift-module-cache
CLANG_MODULE_CACHE := $(CURDIR)/.build/clang-cache

build:
	@./scripts/build_app.sh

test:
	@mkdir -p "$(SWIFT_MODULE_CACHE)" "$(CLANG_MODULE_CACHE)"
	@CLANG_MODULE_CACHE_PATH="$(CLANG_MODULE_CACHE)" \
	swift run --disable-sandbox --scratch-path .build \
		-Xswiftc -module-cache-path -Xswiftc "$(SWIFT_MODULE_CACHE)" \
		TopSwitchTests

run: build
	@open build/TopSwitch.app

install: build
	@rm -rf /Applications/TopSwitch.app
	@cp -R build/TopSwitch.app /Applications/TopSwitch.app
	@echo "✅ 已安装到 /Applications/TopSwitch.app"

release:
	@./scripts/package_release.sh "$(VERSION)"

clean:
	@rm -rf .build build
