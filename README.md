# facebetter-deps

Third-party dependencies for the Facebetter engine. Sources live in `libs/`. Upstream versions are listed in `VERSIONS`. Prebuilt binaries are GitHub Release assets and are not committed.

fb downloads one archive for the current platform and checks its SHA256. After extraction:

```text
include/
lib/
```

`apple.tar.gz` contains static xcframeworks for `macos-arm64_x86_64`, `ios-arm64`, and `ios-arm64_x86_64-simulator`. Android and Windows keep each ABI in its own directory. Linux and Web are a single directory.

The package version is the git tag, such as `v1.0.0`. It is not the upstream version in `VERSIONS`.

## Libraries

| Directory | Version | Release package |
|---|---|---|
| `libs/mnn` | 3.6.2 | static library or xcframework slice |
| `libs/openssl` | 3.5.10 | static library |
| `libs/libyuv` | 1994 | static library |
| `libs/spdlog` | 1.15.3 | static library |
| `libs/glm` | 1.0.1 | headers |
| `libs/nlohmann_json` | 3.12.0 | headers |
| `libs/cpp-httplib` | 0.71.0 | headers |
| `libs/stb` | snapshot | headers |
| `libs/ghc` | 1.5.14 | headers |
| `libs/googletest` | 1.17.0 | not in the runtime package |
| `libs/glfw` | 3.3.10 | not in the runtime package |
| `libs/glad` | 0.1.36 | not in the runtime package |
| `libs/imgui` | 1.91.9 | not in the runtime package |
| `libs/libzip` | 1.11.4 | not in the runtime package |

Platform ids are in `cmake/platforms.cmake`. `cmake/prebuilt.cmake` lists which libraries go into a package.

Upstream tests, docs, examples, and fuzz targets are not imported. License files stay in each library directory. The stb, nlohmann_json, ghc, and glad licenses are in their headers.
