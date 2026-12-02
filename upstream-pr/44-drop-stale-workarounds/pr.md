# Drop workarounds the current library versions no longer need

These workarounds are no longer needed with the pinned versions:

| Recipe | Removed | Not needed since | Why |
|---|---|---|---|
| vid.stab | `FindSSE` `sed`, `-DCMAKE_SYSTEM_ARCH` | 1.1.1 | `FindSSE` checks the compiler instead of `/proc/cpuinfo`. Removing it turns SSE2 back on for amd64. |
| vid.stab | `-ldl` | always | vid.stab does not use `dlopen`, and musl's `libdl.a` is empty. |
| libssh | `Libs.private`, `Cflags.private` | always | `LIBSSH_STATIC` is only used on Windows, `-lssh` is in `Libs`. |
| x265 | `sed` removing `-DENABLE_SHARED=OFF` | always | `CMAKEFLAGS` sets it on every cmake call. |
| libjxl | `-lstdc++` for `libjxl.pc`, `libjxl_cms.pc` | 0.10.0 | libjxl adds it itself. `libjxl_threads.pc` still needs it. |
| xeve | `mc_filter_bilin` rename | 0.5.1 | The functions are `static`. |
| vvenc | `s/-Werror;//` | 1.13.0 | `-Werror` moved behind `VVENC_ENABLE_WERROR`, which is set to `OFF`. |
| libshine | header `sed`, `-O2` `sed` | 4.0.0 | 4.0.0 has the header fix and no `-O2` in `Makefile.in`. |

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
