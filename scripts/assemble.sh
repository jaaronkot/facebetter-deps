#!/bin/bash
# Combine per-architecture packs into one platform archive.
#
#   ./scripts/assemble.sh macos
#   ./scripts/assemble.sh ios
#   ./scripts/assemble.sh android
#   ./scripts/assemble.sh windows
#   ./scripts/assemble.sh linux
#   ./scripts/assemble.sh wasm
#   ./scripts/assemble.sh apple <macos-slice> <ios-device> <ios-simulator>
#
# macOS arm64 and x86_64 are lipo'd. iOS simulator archs are lipo'd.
# Device and simulator stay apart and are wrapped in static xcframeworks.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DIST="${ROOT}/dist"

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <macos|ios|android|windows|linux|wasm|apple> [slices...]" >&2
  exit 2
fi

require_dir() {
  if [[ ! -d "$1" ]]; then
    echo "Missing pack directory: $1" >&2
    exit 1
  fi
}

same_opensslconf() {
  local name
  for name in opensslconf.h configuration.h; do
    local a="$1/include/openssl/${name}"
    local b="$2/include/openssl/${name}"
    if [[ ! -f "${a}" || ! -f "${b}" ]]; then
      echo "Missing ${name}:" >&2
      echo "  ${a}" >&2
      echo "  ${b}" >&2
      exit 1
    fi
    if ! cmp -s "${a}" "${b}"; then
      echo "${name} differs:" >&2
      echo "  ${a}" >&2
      echo "  ${b}" >&2
      exit 1
    fi
  done
}

lipo_slices() {
  local left="$1"
  local right="$2"
  local out="$3"
  require_dir "${left}/lib"
  require_dir "${right}/lib"
  same_opensslconf "${left}" "${right}"
  rm -rf "${out}"
  mkdir -p "${out}/lib" "${out}/include"
  cp -R "${left}/include/." "${out}/include/"
  local lib name
  for lib in "${left}/lib/"*; do
    name="$(basename "${lib}")"
    if [[ ! -f "${right}/lib/${name}" ]]; then
      echo "Missing ${name} in ${right}/lib" >&2
      exit 1
    fi
    lipo -create "${lib}" "${right}/lib/${name}" -output "${out}/lib/${name}"
  done
}

tar_dir() {
  local archive="$1"
  shift
  tar -C "${DIST}" -czf "${archive}" "$@"
}

mode="$1"
shift

case "${mode}" in
  macos)
    lipo_slices "${DIST}/macos-arm64" "${DIST}/macos-x86_64" \
      "${DIST}/macos-arm64_x86_64"
    tar_dir "${DIST}/macos.tar.gz" macos-arm64_x86_64
    ;;
  ios)
    lipo_slices "${DIST}/ios-simulator-arm64" "${DIST}/ios-simulator-x86_64" \
      "${DIST}/ios-arm64_x86_64-simulator"
    require_dir "${DIST}/ios-arm64/lib"
    tar_dir "${DIST}/ios.tar.gz" ios-arm64 ios-arm64_x86_64-simulator
    ;;
  android)
    require_dir "${DIST}/android-arm64-v8a/lib"
    require_dir "${DIST}/android-armeabi-v7a/lib"
    rm -rf "${DIST}/android"
    mkdir -p "${DIST}/android"
    cp -R "${DIST}/android-arm64-v8a" "${DIST}/android/arm64-v8a"
    cp -R "${DIST}/android-armeabi-v7a" "${DIST}/android/armeabi-v7a"
    tar_dir "${DIST}/android.tar.gz" android
    ;;
  windows)
    require_dir "${DIST}/windows-x64/lib"
    require_dir "${DIST}/windows-x86/lib"
    rm -rf "${DIST}/windows"
    mkdir -p "${DIST}/windows"
    cp -R "${DIST}/windows-x64" "${DIST}/windows/x64"
    cp -R "${DIST}/windows-x86" "${DIST}/windows/x86"
    tar_dir "${DIST}/windows.tar.gz" windows
    ;;
  linux)
    cp -f "${DIST}/linux-x86_64.tar.gz" "${DIST}/linux.tar.gz"
    ;;
  wasm)
    if [[ ! -f "${DIST}/wasm.tar.gz" ]]; then
      echo "Missing ${DIST}/wasm.tar.gz" >&2
      exit 1
    fi
    ;;
  apple)
    if [[ $# -ne 3 ]]; then
      echo "Usage: $0 apple <macos-slice> <ios-device> <ios-simulator>" >&2
      exit 2
    fi
    macos="$1"
    device="$2"
    sim="$3"
    require_dir "${macos}/lib"
    require_dir "${device}/lib"
    require_dir "${sim}/lib"
    out="${DIST}/apple"
    rm -rf "${out}"
    mkdir -p "${out}"
    lib=""
    for lib in "${macos}/lib/"*.a; do
      name="$(basename "${lib}" .a)"
      xcodebuild -create-xcframework \
        -library "${macos}/lib/${name}.a" -headers "${macos}/include" \
        -library "${device}/lib/${name}.a" -headers "${device}/include" \
        -library "${sim}/lib/${name}.a" -headers "${sim}/include" \
        -output "${out}/${name}.xcframework"
    done
    tar_dir "${DIST}/apple.tar.gz" apple
    ;;
  *)
    echo "Unknown assemble mode: ${mode}" >&2
    exit 2
    ;;
esac

echo "Assembled ${mode}"
