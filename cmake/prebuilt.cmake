# 打进每个平台 Release 包的编译产物。头文件随包一起走。
set(FB_DEPS_PREBUILT
    mnn
    openssl
    libyuv
    spdlog)

# 只有头文件，放进同一个 Release 包的 include/。
set(FB_DEPS_HEADERS
    glm
    nlohmann_json
    cpp-httplib
    stb
    ghc)

# 源码留在本仓库。fb 打开测试或 Demo 时再取，不进 OBS 用的运行时包。
set(FB_DEPS_SOURCE_ONLY
    googletest
    glfw
    glad
    imgui
    libzip)
