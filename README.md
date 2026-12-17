# facebetter-deps

Facebetter 引擎的三方依赖。源码在 `libs/`，版本在 `VERSIONS`。预编译包发到 GitHub Release，不提交进 git。

fb 按平台下载一个包，解压后是：

```text
include/
lib/
lib/cmake/facebetter-deps.cmake
```

## 库

| 目录 | 版本 | Release 包 |
|---|---|---|
| `libs/mnn` | 3.6.2 | 静态库或 framework |
| `libs/openssl` | 1.1.1w | 静态库 |
| `libs/libyuv` | 1908 | 静态库 |
| `libs/spdlog` | 1.15.3 | 静态库 |
| `libs/glm` | 1.0.1 | 头文件 |
| `libs/nlohmann_json` | 3.12.0 | 头文件 |
| `libs/cpp-httplib` | 0.14.3 | 头文件 |
| `libs/stb` | snapshot | 头文件 |
| `libs/ghc` | 1.5.14 | 头文件 |
| `libs/googletest` | 1.17.0 | 不进运行时包 |
| `libs/glfw` | 3.3.10 | 不进运行时包 |
| `libs/glad` | 0.1.36 | 不进运行时包 |
| `libs/imgui` | 1.91.9 | 不进运行时包 |
| `libs/libzip` | 1.11.4 | 不进运行时包 |

平台 id 在 `cmake/platforms.cmake`。哪些库进包在 `cmake/prebuilt.cmake`。

上游的 test、docs、examples、fuzz 没有入库。许可证文件留在各库目录里；stb、nlohmann_json、ghc、glad 的许可写在头文件里。
