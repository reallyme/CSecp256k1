#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright © 2026 ReallyMe Technologies Limited. All rights reserved
#
# SPDX-License-Identifier: Apache-2.0

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${ROOT}/vendor/secp256k1"
BUILD="${ROOT}/build"
OUT="${ROOT}/out"
ARTIFACT_NAME="CSecp256k1"
XCFRAMEWORK="${OUT}/${ARTIFACT_NAME}.xcframework"
ZIP_PATH="${OUT}/${ARTIFACT_NAME}.xcframework.zip"
CHECKSUM_PATH="${OUT}/${ARTIFACT_NAME}.xcframework.checksum"
IOS_DEPLOYMENT_TARGET="${IOS_DEPLOYMENT_TARGET:-16.0}"
MACOS_DEPLOYMENT_TARGET="${MACOS_DEPLOYMENT_TARGET:-13.0}"

# Every module whose header the Clang module map exports is enabled
# explicitly, so an upstream default flip can never break the module for
# consumers. Keep this list in sync with make_modulemap below.
CMAKE_FLAGS=(
  -DSECP256K1_ENABLE_MODULE_ECDH=ON
  -DSECP256K1_ENABLE_MODULE_RECOVERY=ON
  -DSECP256K1_ENABLE_MODULE_EXTRAKEYS=ON
  -DSECP256K1_ENABLE_MODULE_SCHNORRSIG=ON
  -DSECP256K1_ENABLE_MODULE_MUSIG=ON
  -DSECP256K1_ENABLE_MODULE_ELLSWIFT=ON
  -DSECP256K1_BUILD_TESTS=OFF
  -DSECP256K1_BUILD_BENCHMARK=OFF
  -DSECP256K1_BUILD_EXHAUSTIVE_TESTS=OFF
  -DBUILD_SHARED_LIBS=OFF
)

require_tool() {
  local tool="$1"
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "error: required tool not found: ${tool}" >&2
    exit 1
  fi
}

make_modulemap() {
  local headers_dir="$1"
  local modules_dir
  modules_dir="$(dirname "${headers_dir}")/Modules"

  mkdir -p "${modules_dir}"
  cat > "${modules_dir}/module.modulemap" <<'MODULEMAP'
module CSecp256k1 {
  header "secp256k1.h"
  header "secp256k1_preallocated.h"
  header "secp256k1_ellswift.h"
  header "secp256k1_musig.h"
  header "secp256k1_schnorrsig.h"
  header "secp256k1_extrakeys.h"
  header "secp256k1_ecdh.h"
  header "secp256k1_recovery.h"
}
MODULEMAP

  # SwiftPM discovers static-library module maps from exported Headers
  # directories. Keep the canonical copy in Modules and mirror it into Headers
  # so both Xcode and SwiftPM recognize the Clang module.
  cp "${modules_dir}/module.modulemap" "${headers_dir}/module.modulemap"
}

build_one() {
  local name="$1"
  local sysroot="$2"
  local arch="$3"
  local deployment_target="$4"
  local platform_name="$5"

  local build_dir="${BUILD}/${name}"
  local prefix="${OUT}/slices/${name}"

  cmake -S "${SRC}" -B "${build_dir}" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_SYSTEM_NAME=Darwin \
    -DCMAKE_OSX_SYSROOT="${sysroot}" \
    -DCMAKE_OSX_ARCHITECTURES="${arch}" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="${deployment_target}" \
    -DCMAKE_INSTALL_PREFIX="${prefix}" \
    "${CMAKE_FLAGS[@]}"

  cmake --build "${build_dir}" --config Release
  cmake --install "${build_dir}"

  make_modulemap "${prefix}/include"
  echo "built ${platform_name} ${arch}: ${prefix}/lib/libsecp256k1.a"
}

make_fat_archive() {
  local output="$1"
  shift

  mkdir -p "$(dirname "${output}")"
  lipo -create "$@" -output "${output}"
  lipo -info "${output}"
}

copy_headers() {
  local from="$1"
  local to="$2"

  rm -rf "${to}"
  mkdir -p "${to}/Headers" "${to}/Modules"
  cp "${from}/include/"*.h "${to}/Headers/"
  cp "${from}/Modules/module.modulemap" "${to}/Modules/module.modulemap"
  cp "${from}/include/module.modulemap" "${to}/Headers/module.modulemap"
}

require_tool cmake
require_tool lipo
require_tool xcodebuild
require_tool swift
require_tool zip

if [[ ! -d "${SRC}" ]]; then
  echo "error: missing vendor/secp256k1. Run: git submodule update --init --recursive" >&2
  exit 1
fi

rm -rf "${BUILD}" "${OUT}"
mkdir -p "${BUILD}" "${OUT}/fat" "${OUT}/headers"

build_one "ios-arm64" "iphoneos" "arm64" "${IOS_DEPLOYMENT_TARGET}" "iOS device"
build_one "ios-simulator-arm64" "iphonesimulator" "arm64" "${IOS_DEPLOYMENT_TARGET}" "iOS simulator"
build_one "ios-simulator-x86_64" "iphonesimulator" "x86_64" "${IOS_DEPLOYMENT_TARGET}" "iOS simulator"
build_one "macos-arm64" "macosx" "arm64" "${MACOS_DEPLOYMENT_TARGET}" "macOS"
build_one "macos-x86_64" "macosx" "x86_64" "${MACOS_DEPLOYMENT_TARGET}" "macOS"

make_fat_archive \
  "${OUT}/fat/ios-simulator/libsecp256k1.a" \
  "${OUT}/slices/ios-simulator-arm64/lib/libsecp256k1.a" \
  "${OUT}/slices/ios-simulator-x86_64/lib/libsecp256k1.a"

make_fat_archive \
  "${OUT}/fat/macos/libsecp256k1.a" \
  "${OUT}/slices/macos-arm64/lib/libsecp256k1.a" \
  "${OUT}/slices/macos-x86_64/lib/libsecp256k1.a"

copy_headers "${OUT}/slices/ios-arm64" "${OUT}/headers/ios"
copy_headers "${OUT}/slices/ios-simulator-arm64" "${OUT}/headers/ios-simulator"
copy_headers "${OUT}/slices/macos-arm64" "${OUT}/headers/macos"

rm -rf "${XCFRAMEWORK}" "${ZIP_PATH}" "${CHECKSUM_PATH}"
xcodebuild -create-xcframework \
  -library "${OUT}/slices/ios-arm64/lib/libsecp256k1.a" \
  -headers "${OUT}/headers/ios/Headers" \
  -library "${OUT}/fat/ios-simulator/libsecp256k1.a" \
  -headers "${OUT}/headers/ios-simulator/Headers" \
  -library "${OUT}/fat/macos/libsecp256k1.a" \
  -headers "${OUT}/headers/macos/Headers" \
  -output "${XCFRAMEWORK}"

for slice in "${XCFRAMEWORK}"/*; do
  if [[ -d "${slice}/Headers" ]]; then
    mkdir -p "${slice}/Modules"
    cp "${slice}/Headers/module.modulemap" "${slice}/Modules/module.modulemap"
  fi
done

(
  cd "${OUT}"
  zip -qry "$(basename "${ZIP_PATH}")" "$(basename "${XCFRAMEWORK}")"
)

swift package compute-checksum "${ZIP_PATH}" > "${CHECKSUM_PATH}"

# Smoke test: compile and run a Swift program against the macOS slice through
# the Clang module. Catches a modulemap that references a header the enabled
# module set did not install, before the artifact ships.
SMOKE_DIR="${BUILD}/smoke"
MACOS_SLICE="${XCFRAMEWORK}/macos-arm64_x86_64"
mkdir -p "${SMOKE_DIR}"
cat > "${SMOKE_DIR}/smoke.swift" <<'SMOKE'
import CSecp256k1
import Darwin

guard let context = secp256k1_context_create(UInt32(SECP256K1_CONTEXT_NONE)) else {
    exit(1)
}
secp256k1_context_destroy(context)
print("smoke test: CSecp256k1 module imports and links")
SMOKE
xcrun swiftc "${SMOKE_DIR}/smoke.swift" \
  -I "${MACOS_SLICE}/Headers" \
  "${MACOS_SLICE}/libsecp256k1.a" \
  -o "${SMOKE_DIR}/smoke"
"${SMOKE_DIR}/smoke"

echo "created: ${XCFRAMEWORK}"
echo "created: ${ZIP_PATH}"
echo "checksum: $(cat "${CHECKSUM_PATH}")"
