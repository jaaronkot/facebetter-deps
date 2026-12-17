# Release 资源名和 CI 矩阵用同一套平台 id。
# 一个平台一个压缩包，fb 按当前架构下载其中一份。

set(FB_DEPS_PLATFORMS
    macos-arm64
    macos-x86_64
    ios-arm64
    ios-simulator-arm64
    ios-simulator-x86_64
    android-arm64-v8a
    android-armeabi-v7a
    linux-x86_64
    windows-x64
    windows-x86
    wasm)
