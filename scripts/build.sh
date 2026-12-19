#!/bin/bash
# Build one facebetter-deps platform.
#
#   ./scripts/build.sh macos-arm64
#   ./scripts/build.sh linux-x86_64 windows-x64
#   ./scripts/build.sh ios-arm64 android-arm64-v8a
#
# Matches the engine: C++17, static libs, -fPIC, Release.
# macOS uses fb's ios.toolchain.cmake (MAC_ARM64 min 11.0, MAC min 11.0).
# iOS uses the same toolchain and its default deployment target (13.0).
# Android uses NDK 27.3.13750724, android-24, c++_static.
# MNN runs on CPU only (MNN_FORWARD_CPU). OpenCV stays on for ImageProcess.
# ARM82 and AVX2 stay on for Precision_Low. GPU backends and AVX512 are off.
# SME2 and MNN_USE_THREAD_POOL=OFF (GCD) are both upstream choices that ran
# fb's models 1.4-3x slower on an Apple M5, so SME2 stays off and the pool on.
# windows-x64 MNN also needs mingw-w64 as.exe. MSVC drops the .S GEMM kernels
# unless MNN_ASSEMBLER points at that assembler, and the C++ fallback is slower.
# MNN source edits live in patches/mnn. Every platform applies them before the
# MNN build and restores libs/mnn afterwards, so an upstream drop-in does not
# silently lose the per-session thread pool.
# Android passes MNN_BUILD_FOR_ANDROID_COMMAND so the OpenCV object library configures.
# OpenSSL is the official 3.5 Configure build with assembly left on. Web has no
# perlasm target, so that one build passes no-asm. Do not pass no-deprecated:
# fb still calls HMAC().
# FB_DEPS_ONLY=mnn rebuilds one library and keeps the others.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
NDK="${ANDROID_NDK:-${HOME}/Library/Android/sdk/ndk/27.3.13750724}"
IOS_TC="${FB_IOS_TOOLCHAIN:-${ROOT}/cmake/ios.toolchain.cmake}"

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <platform> [platform...]" >&2
  echo "  macos-arm64 macos-x86_64" >&2
  echo "  ios-arm64 ios-simulator-arm64 ios-simulator-x86_64" >&2
  echo "  android-arm64-v8a android-armeabi-v7a" >&2
  echo "  linux-x86_64 windows-x64 windows-x86 wasm" >&2
  exit 2
fi

toolchain_args() {
  local id="$1"
  case "${id}" in
    macos-arm64)
      printf '%s\0' -DCMAKE_TOOLCHAIN_FILE="${IOS_TC}" -DPLATFORM=MAC_ARM64
      ;;
    macos-x86_64)
      printf '%s\0' -DCMAKE_TOOLCHAIN_FILE="${IOS_TC}" -DPLATFORM=MAC
      ;;
    ios-arm64)
      printf '%s\0' -DCMAKE_TOOLCHAIN_FILE="${IOS_TC}" -DPLATFORM=OS64 -DARCHS=arm64
      ;;
    ios-simulator-arm64)
      printf '%s\0' -DCMAKE_TOOLCHAIN_FILE="${IOS_TC}" -DPLATFORM=SIMULATORARM64 -DARCHS=arm64
      ;;
    ios-simulator-x86_64)
      printf '%s\0' -DCMAKE_TOOLCHAIN_FILE="${IOS_TC}" -DPLATFORM=SIMULATOR64 -DARCHS=x86_64
      ;;
    android-arm64-v8a)
      printf '%s\0' -DCMAKE_TOOLCHAIN_FILE="${NDK}/build/cmake/android.toolchain.cmake" \
        -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-24 -DANDROID_STL=c++_static \
        -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON
      ;;
    android-armeabi-v7a)
      printf '%s\0' -DCMAKE_TOOLCHAIN_FILE="${NDK}/build/cmake/android.toolchain.cmake" \
        -DANDROID_ABI=armeabi-v7a -DANDROID_PLATFORM=android-24 -DANDROID_STL=c++_static \
        -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON
      ;;
    linux-x86_64)
      ;;
    windows-x64|windows-x86)
      printf '%s\0' -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreadedDLL
      ;;
    wasm)
      local em_bin em_dir em_tc
      em_bin="$(command -v emcc || true)"
      if [[ -z "${em_bin}" ]]; then
        echo "emcc not found. Install Emscripten before building wasm." >&2
        exit 1
      fi
      em_bin="$(realpath "${em_bin}")"
      em_dir="$(dirname "${em_bin}")"
      em_tc=""
      for candidate in \
        "${em_dir}/cmake/Modules/Platform/Emscripten.cmake" \
        "${em_dir}/../libexec/cmake/Modules/Platform/Emscripten.cmake" \
        "${EMSDK:-}/upstream/emscripten/cmake/Modules/Platform/Emscripten.cmake"
      do
        if [[ -f "${candidate}" ]]; then
          em_tc="$(realpath "${candidate}")"
          break
        fi
      done
      if [[ -z "${em_tc}" ]]; then
        echo "Emscripten CMake toolchain not found next to ${em_bin}" >&2
        exit 1
      fi
      # SSE kernels lower to WASM SIMD. The host page is not built with pthreads.
      # SIMD flags are applied only when building MNN. spdlog's fmt calls
      # malloc from an SSE path and does not compile under -msse4.1 here.
      printf '%s\0' -DCMAKE_TOOLCHAIN_FILE="${em_tc}"
      ;;
    *)
      echo "Unknown platform: ${id}" >&2
      exit 2
      ;;
  esac
}

build_platform() {
  local id="$1"
  local -a tc=()
  while IFS= read -r -d '' arg; do
    tc+=("${arg}")
  done < <(toolchain_args "${id}")

  case "${id}" in
    macos-*|ios-*)
      if [[ ! -f "${IOS_TC}" ]]; then
        echo "iOS toolchain not found: ${IOS_TC}" >&2
        exit 1
      fi
      ;;
  esac

  local b="${ROOT}/build/${id}"
  local only="${FB_DEPS_ONLY:-}"
  if [[ -n "${only}" ]]; then
    rm -rf "${b}/${only}"
  else
    rm -rf "${b}"
  fi
  mkdir -p "${b}"

  local android=0
  case "${id}" in
    android-*) android=1 ;;
  esac

  # Inference is MNN_FORWARD_CPU. ImageProcess needs OpenCV.
  # ARM82 / AVX2 are the CPU fp16 and x86 paths used by Precision_Low.
  local -a mnn_opts=(
    -DMNN_BUILD_SHARED_LIBS=OFF
    -DMNN_SEP_BUILD=OFF
    -DMNN_BUILD_TOOLS=OFF
    -DMNN_BUILD_DEMO=OFF
    -DMNN_BUILD_TEST=OFF
    -DMNN_BUILD_BENCHMARK=OFF
    -DMNN_BUILD_CONVERTER=OFF
    -DMNN_BUILD_OPENCV=ON
    -DMNN_BUILD_LLM=OFF
    -DMNN_BUILD_AUDIO=OFF
    -DMNN_ARM82=ON
    -DMNN_AVX2=ON
    -DMNN_AVX512=OFF
    -DMNN_SME2=OFF
    -DMNN_KLEIDIAI=OFF
    -DMNN_METAL=OFF
    -DMNN_COREML=OFF
    -DMNN_OPENCL=OFF
    -DMNN_OPENGL=OFF
    -DMNN_VULKAN=OFF
    -DMNN_CUDA=OFF
    -DMNN_MUSA=OFF
    -DMNN_TENSORRT=OFF
    -DMNN_NNAPI=OFF
    -DMNN_NPU=OFF
    -DMNN_QNN=OFF
    -DMNN_HEXAGON=OFF
    -DMNN_RKNN=OFF
    -DMNN_NEUROPILOT=OFF
    -DMNN_OPENMP=OFF
    -DMNN_USE_THREAD_POOL=ON
  )
  if [[ "${android}" -eq 1 ]]; then
    mnn_opts+=(-DMNN_BUILD_FOR_ANDROID_COMMAND=ON)
  fi
  if [[ "${id}" == wasm ]]; then
    mnn_opts+=(
      -DMNN_USE_SSE=ON
      -DMNN_AVX2=OFF
      -DMNN_USE_THREAD_POOL=OFF
      -DMNN_FORBID_MULTI_THREAD=ON
    )
  fi

  local jobs="${CMAKE_BUILD_PARALLEL_LEVEL:-}"
  if [[ -z "${jobs}" ]]; then
    if jobs="$(nproc 2>/dev/null)" && [[ -n "${jobs}" ]]; then
      :
    elif [[ -n "${NUMBER_OF_PROCESSORS:-}" ]]; then
      jobs="${NUMBER_OF_PROCESSORS}"
    elif jobs="$(sysctl -n hw.ncpu 2>/dev/null)" && [[ -n "${jobs}" ]]; then
      :
    else
      jobs=4
    fi
  fi

  cmake_lib() {
    local name="$1"
    shift
    local -a simd=()
    if [[ "${id}" == wasm && "${name}" == mnn ]]; then
      simd+=(
        "-DCMAKE_C_FLAGS=-msimd128 -msse4.1"
        "-DCMAKE_CXX_FLAGS=-msimd128 -msse4.1"
      )
    elif [[ "${id}" == wasm && "${name}" == spdlog ]]; then
      # Emscripten 7 no longer exposes malloc/std::abort through the headers
      # fmt and spdlog include.
      simd+=("-DCMAKE_CXX_FLAGS=-include stdlib.h -include cstdlib")
    fi
    echo "===== ${id} ${name} (${jobs} jobs) ====="
    local -a cmd=(
      cmake -S "${ROOT}/libs/${name}" -B "${b}/${name}" -G Ninja
      -DCMAKE_BUILD_TYPE=Release
      -DCMAKE_POSITION_INDEPENDENT_CODE=ON
      -DCMAKE_CXX_STANDARD=17
    )
    if [[ ${#tc[@]} -gt 0 ]]; then
      cmd+=("${tc[@]}")
    fi
    if [[ ${#simd[@]} -gt 0 ]]; then
      cmd+=("${simd[@]}")
    fi
    cmd+=("$@")
    "${cmd[@]}"
    # macOS /bin/bash 3.2 treats "${empty[@]}" as unbound under set -u.
    if [[ "${name}" == libyuv ]]; then
      cmake --build "${b}/${name}" -j "${jobs}" --target yuv
    else
      cmake --build "${b}/${name}" -j "${jobs}"
    fi
  }

  want() { [[ -z "${only}" || "${only}" == "$1" ]]; }

  if want openssl; then
    build_openssl "${id}" "${jobs}"
  fi
  if want libyuv; then
    # Tools and the shared library pull in a host libjpeg when one is installed.
    # The static library is the only thing that ships.
    cmake_lib libyuv -DUNIT_TEST=OFF -DLIBYUV_DISABLE_JPEG=ON
  fi
  if want spdlog; then
    cmake_lib spdlog \
      -DBUILD_SHARED_LIBS=OFF \
      -DSPDLOG_BUILD_PIC=ON \
      -DSPDLOG_BUILD_TESTS=OFF \
      -DSPDLOG_BUILD_EXAMPLE=OFF \
      -DSPDLOG_FMT_EXTERNAL=OFF \
      -DSPDLOG_INSTALL=OFF \
      -DSPDLOG_NO_EXCEPTIONS=ON
  fi
  if want mnn; then
    if [[ "${id}" == windows-x64 ]]; then
      use_mingw_assembler
    fi
    apply_mnn_patches
    trap restore_mnn_sources EXIT
    cmake_lib mnn "${mnn_opts[@]}"
    restore_mnn_sources
    trap - EXIT
  fi
}

# Upstream MNN keeps one process-wide pool with two task slots, so concurrent
# models serialize. The patch gives each CPU runtime its own pool. It is
# applied on every platform, including wasm where the thread pool is compiled
# out, so the same sources are built everywhere.
apply_mnn_patches() {
  local patch="${ROOT}/patches/mnn/0001-per-session-thread-pool.patch"
  if [[ ! -f "${patch}" ]]; then
    echo "MNN patch missing: ${patch}" >&2
    exit 1
  fi
  if ! git -C "${ROOT}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "Applying the MNN patch needs a git checkout of facebetter-deps." >&2
    exit 1
  fi
  if git -C "${ROOT}" apply --check --whitespace=nowarn "${patch}" >/dev/null 2>&1; then
    git -C "${ROOT}" apply --whitespace=nowarn "${patch}"
    echo "Applied ${patch}"
    return 0
  fi
  if git -C "${ROOT}" apply --reverse --check --whitespace=nowarn "${patch}" >/dev/null 2>&1; then
    echo "MNN patch already applied"
    return 0
  fi
  echo "MNN patch does not apply. Refresh patches/mnn against the new libs/mnn." >&2
  git -C "${ROOT}" apply --check --whitespace=nowarn "${patch}" >&2 || true
  exit 1
}

restore_mnn_sources() {
  local patch="${ROOT}/patches/mnn/0001-per-session-thread-pool.patch"
  if [[ ! -f "${patch}" ]]; then
    return 0
  fi
  if git -C "${ROOT}" apply --reverse --check --whitespace=nowarn "${patch}" >/dev/null 2>&1; then
    git -C "${ROOT}" apply --reverse --whitespace=nowarn "${patch}"
    echo "Restored libs/mnn"
  fi
}

# MNN's MSVC build ignores *.S unless MNN_ASSEMBLER is GNU as for
# x86_64-w64-mingw32. Git's msys as emits objects link.exe cannot use.
use_mingw_assembler() {
  assembler_target() {
    "$1" --version 2>&1 | tr '`' "'" \
      | sed -n "s/.*target of '\\([^']*\\)'.*/\\1/p" | head -n 1
  }

  local candidate target found=""
  if [[ -n "${MNN_ASSEMBLER:-}" ]]; then
    if [[ ! -f "${MNN_ASSEMBLER}" ]]; then
      echo "MNN_ASSEMBLER does not exist: ${MNN_ASSEMBLER}" >&2
      exit 1
    fi
    found="${MNN_ASSEMBLER}"
  else
    local -a candidates=()
    local roots=(
      "/c/tools/mingw64/bin"
      "/c/mingw64/bin"
      "/c/msys64/mingw64/bin"
      "/c/tools/msys64/mingw64/bin"
      "/c/ProgramData/chocolatey/lib/mingw"
      "/c/ProgramData/mingw64/bin"
      "/c/Program Files/mingw-w64"
    )
    local root
    for root in "${roots[@]}"; do
      [[ -d "${root}" ]] || continue
      while IFS= read -r candidate; do
        candidates+=("${candidate}")
      done < <(find "${root}" -name as.exe -type f 2>/dev/null || true)
    done
    for candidate in "${candidates[@]+"${candidates[@]}"}"; do
      target="$(assembler_target "${candidate}")"
      if [[ "${target}" == *mingw* ]]; then
        found="${candidate}"
        break
      fi
    done
    if [[ -z "${found}" ]]; then
      echo "windows-x64 MNN needs mingw-w64 as.exe so the .S GEMM kernels are built." >&2
      echo "Install MinGW-w64 and re-run, or set MNN_ASSEMBLER to its as.exe." >&2
      echo "Do not point it at Git for Windows usr/bin/as.exe." >&2
      exit 1
    fi
  fi

  if command -v cygpath >/dev/null 2>&1; then
    found="$(cygpath -m "${found}")"
  fi
  target="$(assembler_target "${found}")"
  if [[ "${target}" != *mingw* ]]; then
    echo "MNN_ASSEMBLER target is '${target:-unknown}'. Need x86_64-w64-mingw32 as.exe: ${found}" >&2
    exit 1
  fi
  export MNN_ASSEMBLER="${found}"
  echo "MNN_ASSEMBLER=${MNN_ASSEMBLER} (${target})"
}

# Official Configure. Assembly stays on except for Web, which has no perlasm
# target. Windows x86 and x64 need NASM on PATH; MinGW as cannot assemble
# these .asm files. HMAC() is deprecated in 3.x and still linked, so this does
# not pass no-deprecated.
build_openssl() {
  local id="$1"
  local jobs="$2"
  local src="${ROOT}/libs/openssl"
  local b="${ROOT}/build/${id}/openssl"
  rm -rf "${b}"
  mkdir -p "${b}"

  local target=""
  local -a opts=(no-shared no-apps no-tests no-docs)
  local -a cflags=()
  case "${id}" in
    macos-arm64)
      target=darwin64-arm64-cc
      cflags+=(-mmacosx-version-min=11.0 -fPIC)
      ;;
    macos-x86_64)
      target=darwin64-x86_64-cc
      cflags+=(-mmacosx-version-min=11.0 -fPIC)
      ;;
    ios-arm64)
      target=ios64-xcrun
      cflags+=(-miphoneos-version-min=13.0)
      ;;
    ios-simulator-arm64)
      target=iossimulator-arm64-xcrun
      cflags+=(-mios-simulator-version-min=13.0)
      ;;
    ios-simulator-x86_64)
      target=iossimulator-x86_64-xcrun
      cflags+=(-mios-simulator-version-min=13.0)
      ;;
    android-arm64-v8a)
      target=android-arm64
      # 16 KB pages are required for 64-bit libraries on Android 15+.
      cflags+=(-D__ANDROID_API__=24 -Wl,-z,max-page-size=16384)
      ;;
    android-armeabi-v7a)
      target=android-arm
      cflags+=(-D__ANDROID_API__=24)
      ;;
    linux-x86_64)
      target=linux-x86_64
      cflags+=(-fPIC)
      ;;
    windows-x64) target=VC-WIN64A ;;
    windows-x86) target=VC-WIN32 ;;
    wasm)
      target=linux-generic32
      opts+=(no-asm no-threads no-afalgeng no-dso no-module)
      ;;
    *)
      echo "No OpenSSL target for ${id}" >&2
      exit 2
      ;;
  esac

  local prefix="${b}/install"
  local configure="${src}/Configure"
  if command -v cygpath >/dev/null 2>&1; then
    prefix="$(cygpath -m "${prefix}")"
    configure="$(cygpath -m "${configure}")"
  fi

  echo "===== ${id} openssl (${target}) ====="
  (
    cd "${b}"
    if [[ "${id}" == android-* ]]; then
      export ANDROID_NDK_ROOT="${NDK}"
      local prebuilt="${NDK}/toolchains/llvm/prebuilt"
      local host
      host="$(basename "$(echo "${prebuilt}"/*)")"
      export PATH="${prebuilt}/${host}/bin:${PATH}"
    fi
    if [[ "${id}" == wasm ]]; then
      export CC=emcc CXX=em++ AR=emar RANLIB=emranlib
    fi
    if [[ "${id}" == windows-* ]]; then
      if ! command -v nasm >/dev/null 2>&1; then
        echo "Windows OpenSSL needs NASM on PATH. MinGW as cannot assemble it." >&2
        exit 1
      fi
      # Git for Windows provides GNU link.exe. nmake must run MSVC's link.exe.
      if ! command -v cl >/dev/null 2>&1; then
        echo "Windows OpenSSL needs cl.exe on PATH. Run from an MSVC environment." >&2
        exit 1
      fi
      export PATH="$(dirname "$(command -v cl)"):${PATH}"
      perl "${configure}" "${target}" "${opts[@]}" \
        --prefix="${prefix}" --libdir=lib
      nmake
      nmake install_dev
    else
      perl "${configure}" "${target}" "${opts[@]}" \
        --prefix="${prefix}" --libdir=lib ${cflags+"${cflags[@]}"}
      make -j "${jobs}"
      make install_dev
    fi
  )
  require_openssl_asm "${id}" "${b}/install"
}

require_openssl_asm() {
  local id="$1"
  local prefix="$2"
  if [[ "${id}" == wasm || "${id}" == windows-* ]]; then
    return
  fi
  local lib="${prefix}/lib/libcrypto.a"
  if ! nm -g "${lib}" 2>/dev/null | grep -E 'aesni_|aes_v8_|bsaes_' >/dev/null; then
    echo "OpenSSL ${id} is missing AES assembly symbols in ${lib}" >&2
    exit 1
  fi
  echo "OpenSSL ${id} assembly symbols present"
}

for id in "$@"; do
  build_platform "${id}"
done
