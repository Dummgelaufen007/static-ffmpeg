# Drop the x265 workarounds that 4.4 made obsolete

HDR10+ took two patches: one to put the flag on the high-bit-depth `cmake` calls, one for a missing include in the `dynamicHDR10` sources those builds compile. 4.4 settles both — `MULTILIB_CMAKE_ARGS` carries the flag, and the include is in the source.

`ENABLE_MULTILIB` replaces `multilib.sh`, and with the script goes the `sed` that appended `${CMAKEFLAGS}` to its `cmake` calls for [issue 620](https://bitbucket.org/multicoreware/x265_git/issues/620/support-passing-cmake-flags-to-multilibsh).

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
