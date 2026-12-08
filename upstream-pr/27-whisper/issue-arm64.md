# whisper filter on arm64 runs without dotprod and i8mm

With `-DGGML_NATIVE=OFF`, ggml sets `-march` on arm64 only from `GGML_CPU_ARM_ARCH`, so the compiler default `armv8-a` applies. A static build has no runtime CPU dispatch, so the whisper filter runs on every arm64 CPU, but never uses dotprod or i8mm, even where the CPU has them.

Which do you prefer?

1. Keep `armv8-a`.
2. Add `-DGGML_CPU_ARM_ARCH=armv8.2-a+dotprod` (or higher with `+i8mm`); the filter gets faster, but crashes on CPUs without these extensions, such as the Cortex-A72 in the Raspberry Pi 4.

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
