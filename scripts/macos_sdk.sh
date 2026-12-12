# Sourced by the product build and the isolated UI test build.
# SwiftBuild with Command Line Tools can supply -sdk to swiftc but omit the
# Clang sysroot at link time. The resulting LC_BUILD_VERSION then advertises
# the deployment target as the SDK, disabling the new AppKit design.
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
sdk_version="$(xcrun --sdk macosx --show-sdk-version)"
sdk_args=(--sdk "$SDKROOT")
if [[ "${sdk_version%%.*}" -ge 26 ]]; then
    sdk_args+=(-Xswiftc -Xclang-linker -Xswiftc "-isysroot$SDKROOT")
fi

verify_linked_sdk() {
    local binary="$1" arch info minimum linked
    for arch in $(lipo -archs "$binary"); do
        info="$(xcrun vtool -arch "$arch" -show-build "$binary")"
        minimum="$(awk '$1=="minos"{print $2}' <<<"$info")"
        linked="$(awk '$1=="sdk"{print $2}' <<<"$info")"
        echo "TopSwitch $arch · SDK $linked · minimum macOS $minimum"
        if [[ "$minimum" != 13.0 || "${linked%%.*}" != "${sdk_version%%.*}" ]]; then
            echo "Unexpected macOS build version (selected SDK $sdk_version)" >&2
            return 1
        fi
    done
}
