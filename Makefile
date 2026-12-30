.PHONY: build test lint-hot-path lint format-check bench-core test-experience test-endurance run install release clean

SWIFT_MODULE_CACHE := $(CURDIR)/.build/swift-module-cache
CLANG_MODULE_CACHE := $(CURDIR)/.build/clang-cache
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

SWIFT_TEST_CMD = mkdir -p "$(SWIFT_MODULE_CACHE)" "$(CLANG_MODULE_CACHE)" && \
	CLANG_MODULE_CACHE_PATH="$(CLANG_MODULE_CACHE)" \
	swift test --disable-sandbox --enable-swift-testing --disable-xctest \
		--scratch-path .build -Xswiftc -module-cache-path -Xswiftc "$(SWIFT_MODULE_CACHE)"

build:
	@./scripts/build_app.sh

lint-hot-path:
	@./scripts/lint_hot_path.sh

lint:
	@xcrun swift-format lint --strict --parallel --configuration .swift-format -r Sources Tests

format-check: lint

bench-core:
	@./scripts/bench_core.sh

test: lint-hot-path
	@$(SWIFT_TEST_CMD) --filter "TopSwitchCoreTests"
	@$(SWIFT_TEST_CMD) --filter "TopSwitchAppTests"

test-experience:
	@./scripts/test_experience.sh

test-endurance:
	@./scripts/test_endurance.sh

run: build
	@open build/TopSwitch.app

install: build
	@rm -rf /Applications/TopSwitch.app
	@ditto build/TopSwitch.app /Applications/TopSwitch.app
	@if [ -x "$(LSREGISTER)" ]; then "$(LSREGISTER)" -u "$(CURDIR)/build/TopSwitch.app" >/dev/null 2>&1 || true; fi
	@rm -rf build/TopSwitch.app
	@echo "✅ 已安装到 /Applications/TopSwitch.app"

release:
	@./scripts/package_release.sh "$(VERSION)"

clean:
	@if [ -x "$(LSREGISTER)" ]; then "$(LSREGISTER)" -u "$(CURDIR)/build/TopSwitch.app" >/dev/null 2>&1 || true; fi
	@rm -rf .build build
