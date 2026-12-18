# Build x265's multilib library with cmake instead of multilib.sh

x265 4.4 added the cmake option `ENABLE_MULTILIB` ([CMakeLists.txt#L997](https://github.com/Multicorewareinc/x265/blob/4.4/source/CMakeLists.txt#L997), [cmake/multilib.cmake](https://github.com/Multicorewareinc/x265/blob/4.4/source/cmake/multilib.cmake)). It follows the same recipe as `build/linux/multilib.sh`: the 10 and 12 bit libraries are built as nested sub-builds and merged into the 8 bit library with `ar -M`. Driving it from cmake removes both `sed`s on the script:

- The script still does not pass `${CMAKEFLAGS}` on to its three `cmake` calls ([issue 620](https://bitbucket.org/multicoreware/x265_git/issues/620/support-passing-cmake-flags-to-multilibsh)). `multilib.cmake` forwards the toolchain, the compilers, `CMAKE_C_FLAGS`/`CMAKE_CXX_FLAGS`, `CMAKE_BUILD_TYPE` and the feature switches, `ENABLE_ALPHA` among them, to the sub-builds itself.
- `MULTILIB_CMAKE_ARGS` reaches only the sub-builds, so `ENABLE_HDR10_PLUS=ON` stays restricted to the 10 and 12 bit builds, as the `sed` on `-DHIGH_BIT_DEPTH=ON` did.

`make -C 8bit install` becomes `make install`: with `ENABLE_MULTILIB` the merged archive is installed from the top-level build.

Built on x86_64/musl with these flags, the installed `libx265.a` exports `x265_api_get_224` and `x265_api_query` for 8 bit plus the `x265_10bit::` and `x265_12bit::` variants, with 4794 `_10bit` and 4721 `_12bit` symbols.

## Changes

| File | Change |
|---|---|
| `Dockerfile` | x265 recipe: `cmake -DENABLE_MULTILIB=ON` with `MULTILIB_CMAKE_ARGS` instead of two `sed`s and `multilib.sh`, install from the top-level build |

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
