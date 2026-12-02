# Drop workarounds the current library versions no longer need

These workarounds are no longer needed with the pinned versions:

- libshine: both `sed`s and the commit link. 4.0.0 has the fix and no `-O2` in `Makefile.in`.
- libssh: `Libs.private` and `Cflags.private`. `LIBSSH_STATIC` is only used on Windows, `-lssh` is in `Libs`.
- x265: the `sed` removing `-DENABLE_SHARED=OFF`. `CMAKEFLAGS` sets it on every cmake call.
- xeve: the `mc_filter_bilin` rename. It only matches `static` functions.
- libjxl: `-lstdc++` for `libjxl.pc` and `libjxl_cms.pc`, libjxl adds it itself. `libjxl_threads.pc` still needs it.
- vvenc: `s/-Werror;//`. The file has no `-Werror`, and `VVENC_ENABLE_WERROR=OFF` is set.
- vid.stab: the `FindSSE` `sed`, `-DCMAKE_SYSTEM_ARCH` and `-ldl`. This turns SSE2 back on for amd64.

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
