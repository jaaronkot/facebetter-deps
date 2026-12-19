# facebetter-deps

Facebetter 引擎的三方依赖仓。公开仓库。只有上游源码和这个仓自己的构建脚本，没有 Facebetter 的密钥或资源包。

## 目录

```text
libs/<name>/          # 上游快照，目录名不带版本
VERSIONS              # 每个库的版本
cmake/platforms.cmake # 平台 id
cmake/prebuilt.cmake  # 谁打进 Release 包
build/<平台>/         # 编译缓存，不入库
dist/                 # 本地打出来的包，不入库
```

版本以 `VERSIONS` 为准。升级时换 `libs/<name>/` 的内容，并改这一行。

## 约定

- 编译产物放 GitHub Release。git 里不放 `.a`、`.lib`、`.so`、`.dylib`、`.dll`、framework 二进制。
- 一个平台一个 Release 包。包内是 `include/`、`lib/`、`lib/cmake/facebetter-deps.cmake`。
- 拷贝上游时丢掉 test、docs、examples、fuzz。留源码、头文件、上游 CMakeLists 和 LICENSE。
- 我们改的构建选项写在 `scripts/build.sh`，不要散落进上游目录。OpenSSL 用上游 `Configure` 编，源码整棵留在 `libs/openssl`。除 Web 外不要加 `no-asm`。不要加 `no-deprecated`，fb 还在调用 `HMAC()`。
- MNN 的源码改动只放在 `patches/mnn/`。`scripts/build.sh` 给每个平台编 MNN 之前打上这些补丁，编完再撤掉，`libs/mnn` 保持上游快照。升级后补丁对不上时构建会失败，需要按新源码重做补丁。
- 预编译进包的是 mnn、openssl、libyuv、spdlog。glm、nlohmann_json、cpp-httplib、stb、ghc 只带头文件。googletest、glfw、glad、imgui、libzip 不进运行时包。

## 构建

平台 id：`macos-arm64`、`macos-x86_64`、`ios-arm64`、`ios-simulator-arm64`、`ios-simulator-x86_64`、`android-arm64-v8a`、`android-armeabi-v7a`、`linux-x86_64`、`windows-x64`、`windows-x86`、`wasm`。

编译缓存放 `build/<平台>/`。不要把缓存放在 `build/` 根上。

`windows-x64` 的 MNN 要编进 `.S` GEMM。构建前把 `MNN_ASSEMBLER` 指到 mingw-w64 的 `as.exe`（目标三元组含 `mingw`）。CI 用 Chocolatey 的 `mingw` 包。不要用 Git 自带的 `usr/bin/as.exe`，那个产物 MSVC 链不进去。`windows-x86` 上游只走 C++ kernel。

Windows 的 OpenSSL 汇编用 NASM，不用上面的 MinGW `as.exe`。CI 安装 `nasm` 和 Strawberry Perl，构建时把它们放在 `PATH` 前面。
