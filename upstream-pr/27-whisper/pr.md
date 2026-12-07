# Add whisper

Adds the `whisper` audio filter, speech-to-text with [whisper.cpp](https://github.com/ggml-org/whisper.cpp), as asked in #713. It builds on the `whisper` branch; the linking issue there comes from `whisper.pc`.

whisper.cpp installs `Libs: -L${libdir} -lggml  -lggml-base -lwhisper` ([whisper.pc.in#L9](https://github.com/ggml-org/whisper.cpp/blob/v1.9.5/cmake/whisper.pc.in#L9)). A static link needs `-lwhisper` before the ggml archives and the CPU backend `libggml-cpu.a`, which is not listed, so ffmpeg's configure fails with `undefined reference to 'ggml_backend_free'`. The sed fixes the order and adds `-lggml-cpu`, `-lstdc++`, `-lm` and `-fopenmp`.

`af_whisper` calls `ggml_backend_load_all()` ([af_whisper.c#L96](https://github.com/FFmpeg/FFmpeg/blob/n9.0.2/libavfilter/af_whisper.c#L96)), which searches for backend plugins with `dlopen`. In a static build the CPU backend is compiled in and musl's static `dlopen` always fails, so the sed on `ggml-backend-dl.cpp`/`.h` stubs `dlopen`, `dlsym`, `dlerror` and `dlclose` and keeps them out of the binary.

`GGML_NATIVE=OFF` avoids `-march=native`; ggml still enables AVX2, FMA, F16C and BMI2, so on amd64 the filter needs an AVX2 CPU. Examples, tests and server are not built. `README.md` lists whisper.

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
