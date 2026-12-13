.PHONY: build test lint-hot-path bench-core test-experience test-endurance run install release clean

SWIFT_MODULE_CACHE := $(CURDIR)/.build/swift-module-cache
CLANG_MODULE_CACHE := $(CURDIR)/.build/clang-cache
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

build:
	@./scripts/build_app.sh

lint-hot-path:
	@./scripts/lint_hot_path.sh

bench-core:
	@./scripts/bench_core.sh

test: lint-hot-path
	@mkdir -p "$(SWIFT_MODULE_CACHE)" "$(CLANG_MODULE_CACHE)"
	@CLANG_MODULE_CACHE_PATH="$(CLANG_MODULE_CACHE)" \
	swift run --disable-sandbox --scratch-path .build \
		-Xswiftc -module-cache-path -Xswiftc "$(SWIFT_MODULE_CACHE)" \
		TopSwitchTests

test-experience:
	@./scripts/test_experience.sh

test-endurance:
	@./scripts/test_endurance.sh

run: build
	@open build/TopSwitch.app

install: build
	@rm -rf /Applications/TopSwitch.app
	@cp -R build/TopSwitch.app /Applications/TopSwitch.app
	@if [ -x "$(LSREGISTER)" ]; then "$(LSREGISTER)" -u "$(CURDIR)/build/TopSwitch.app" >/dev/null 2>&1 || true; fi
	@rm -rf build/TopSwitch.app
	@echo "✅ 已安装到 /Applications/TopSwitch.app"

release:
	@./scripts/package_release.sh "$(VERSION)"

clean:
	@if [ -x "$(LSREGISTER)" ]; then "$(LSREGISTER)" -u "$(CURDIR)/build/TopSwitch.app" >/dev/null 2>&1 || true; fi
	@rm -rf .build build
