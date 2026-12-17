#!/bin/bash
# Pack one platform build into dist/<id>.tar.gz.
#
#   ./scripts/pack.sh linux-x86_64
#
# The archive contains the static libraries and the headers needed to compile
# against them. The CMake package file is not generated yet.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <platform>" >&2
  exit 2
fi

id="$1"
src="${ROOT}/build/${id}"
stage="${ROOT}/dist/${id}"
if [[ ! -d "${src}" ]]; then
  echo "Build directory not found: ${src}" >&2
  exit 1
fi

rm -rf "${stage}"
mkdir -p "${stage}/lib" "${stage}/include"

copy_one() {
  local dir="$1"
  local name="$2"
  local hit
  hit="$(find "${dir}" -type f -name "${name}" ! -path '*/CMakeFiles/*' | head -n 1)"
  if [[ -z "${hit}" ]]; then
    echo "Missing ${name} under ${dir}" >&2
    exit 1
  fi
  cp -f "${hit}" "${stage}/lib/"
}

# OpenSSL's CMake sets OUTPUT_NAME per toolchain. Android is crypto_1_1,
# MSVC x64 is crypto-1_1-x64, other MSVC is crypto-1_1, everyone else is crypto.
if [[ "${id}" == android-* ]]; then
  copy_one "${src}/openssl" 'libcrypto_1_1.a'
  copy_one "${src}/openssl" 'libssl_1_1.a'
elif [[ "${id}" == windows-x64 ]]; then
  copy_one "${src}/openssl" 'libcrypto-1_1-x64.lib'
  copy_one "${src}/openssl" 'libssl-1_1-x64.lib'
elif [[ "${id}" == windows-* ]]; then
  copy_one "${src}/openssl" 'libcrypto-1_1.lib'
  copy_one "${src}/openssl" 'libssl-1_1.lib'
else
  copy_one "${src}/openssl" 'libcrypto.a'
  copy_one "${src}/openssl" 'libssl.a'
fi
if [[ "${id}" == windows-* ]]; then
  copy_one "${src}/libyuv" 'yuv.lib'
  copy_one "${src}/spdlog" 'spdlog.lib'
  copy_one "${src}/mnn" 'MNN.lib'
else
  copy_one "${src}/libyuv" 'libyuv.a'
  copy_one "${src}/spdlog" 'libspdlog.a'
  copy_one "${src}/mnn" 'libMNN.a'
fi

# NDK adds -g even for Release, and static archives keep those sections.
# MNN issue 521: an Android libMNN.a stays ~150MB until debug info is removed.
if [[ "${id}" == android-* ]]; then
  ndk="${ANDROID_NDK:-${HOME}/Library/Android/sdk/ndk/27.3.13750724}"
  strip=""
  for strip in "${ndk}/toolchains/llvm/prebuilt/"*/bin/llvm-strip; do
    [[ -x "${strip}" ]] && break
    strip=""
  done
  if [[ -z "${strip}" ]]; then
    echo "llvm-strip not found under ${ndk}" >&2
    exit 1
  fi
  lib=""
  for lib in "${stage}/lib/"*.a; do
    "${strip}" --strip-debug "${lib}"
  done
fi

mkdir -p "${stage}/include/openssl"
cp -R "${ROOT}/libs/openssl/include/openssl/." "${stage}/include/openssl/"
conf="$(find "${src}/openssl" -path '*/include/openssl/opensslconf.h' | head -n 1)"
if [[ -z "${conf}" ]]; then
  echo "opensslconf.h not found under ${src}/openssl" >&2
  exit 1
fi
cp -f "${conf}" "${stage}/include/openssl/opensslconf.h"

cp -R "${ROOT}/libs/libyuv/include/." "${stage}/include/"
cp -R "${ROOT}/libs/spdlog/include/." "${stage}/include/"
cp -R "${ROOT}/libs/mnn/include/." "${stage}/include/"
cp -R "${ROOT}/libs/glm/glm" "${stage}/include/glm"
cp -f "${ROOT}/libs/nlohmann_json/nlohmann_json.hpp" "${stage}/include/"
cp -f "${ROOT}/libs/cpp-httplib/httplib.h" "${stage}/include/"
mkdir -p "${stage}/include/stb" "${stage}/include/ghc"
cp -f "${ROOT}/libs/stb/include/stb/"* "${stage}/include/stb/"
cp -f "${ROOT}/libs/ghc/include/ghc/"* "${stage}/include/ghc/"

mkdir -p "${ROOT}/dist"
tar -C "${ROOT}/dist" -czf "${ROOT}/dist/${id}.tar.gz" "${id}"
echo "Packed ${ROOT}/dist/${id}.tar.gz"
