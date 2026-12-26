#!/usr/bin/env bash
# Sourced by the product build and verification scripts.
# SwiftBuild with Command Line Tools can supply -sdk to swiftc but omit the
# Clang sysroot at link time. The resulting LC_BUILD_VERSION then advertises
# the deployment target as the SDK, disabling the new AppKit design.

_MACOS_SDK_ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
sdk_root="$(xcrun --sdk macosx --show-sdk-path)"
sdk_version="$(xcrun --sdk macosx --show-sdk-version)"
min_macos_version="$(plutil -extract LSMinimumSystemVersion raw "$_MACOS_SDK_ROOT_DIR/Resources/Info.plist")"
sdk_args=(--sdk "$sdk_root")
if [[ "${sdk_version%%.*}" -ge 26 ]]; then
    sdk_args+=(-Xswiftc -Xclang-linker -Xswiftc "-isysroot$sdk_root")
fi

verify_linked_sdk() {
    local binary="$1" arch info minimum linked
    local -a archs=()
    read -ra archs <<< "$(lipo -archs "$binary")"
    if (( ${#archs[@]} == 0 )); then
        echo "No architectures found in $binary" >&2
        return 1
    fi
    for arch in "${archs[@]}"; do
        info="$(xcrun vtool -arch "$arch" -show-build "$binary")"
        minimum="$(awk '$1=="minos"{print $2}' <<<"$info")"
        linked="$(awk '$1=="sdk"{print $2}' <<<"$info")"
        echo "TopSwitch $arch · SDK $linked · minimum macOS $minimum"
        if [[ "$minimum" != "$min_macos_version" || "${linked%%.*}" != "${sdk_version%%.*}" ]]; then
            echo "Unexpected macOS build version (expected minos $min_macos_version, selected SDK $sdk_version)" >&2
            return 1
        fi
    done
}
