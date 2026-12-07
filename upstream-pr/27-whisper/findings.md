# whisper: findings

Issue: https://github.com/wader/static-ffmpeg/issues/713. wader's WIP branch
`upstream/whisper` (31abc79) used whisper.cpp 1.8.3; the slice uses 1.9.5.

## Link failure in the WIP branch

- `cmake/whisper.pc.in` (1.8.3 and 1.9.5 identical in this line):
  `Libs: -L${libdir} -lggml  -lggml-base -lwhisper`. Static link needs
  `-lwhisper` first and `-lggml-cpu`, which the line omits.
- kadaver, alpine 3.24.4, ffmpeg 9.0.2 configure with the WIP recipe:
  `whisper.cpp: undefined reference to 'ggml_backend_free'`. With
  `-lwhisper -lggml -lggml-cpu -lggml-base -lstdc++ -lm -fopenmp`:
  `CONFIG_WHISPER=yes`.

## Static link of all symbols af_whisper.c uses

- ffmpeg 9.0.2 `libavfilter/af_whisper.c` calls 21 `whisper_*` functions;
  none changed declaration between 1.8.3 and 1.9.5, nor the three params
  structs.
- 1.9.5, patched, OpenMP on: test program referencing all 21 links with
  `-static-pie`, runs, 0 `NEEDED`. 1.8.3 linked the same with OpenMP on and
  off.

## dlopen

- `af_whisper.c:96`: `ff_thread_once(&init_static_once, ggml_backend_load_all)`.
  ggml reaches `dlopen` through `dl_load_library`, in 1.9.5 in
  `ggml/src/ggml-backend-dl.cpp` (`dlclose` in `ggml-backend-dl.h`), in 1.8.3
  in `ggml-backend-reg.cpp`.
- `GGML_BACKEND_DL` with `BUILD_SHARED_LIBS=OFF` is a `FATAL_ERROR`, so the CPU
  backend is compiled in; musl's static `dlopen` is a weak stub that always
  fails.
- After the sed on `ggml-backend-dl.*`: no archive of whisper.cpp references
  `dlopen`/`dlsym`/`dlclose`. The binary still has them, from
  `libgomp.a(oacc-profiling.o)` and `libgomp.a(allocator.o)`.
- Published `mwader/static-ffmpeg:latest` `/ffmpeg` already contains libgomp
  (`GOMP_` 12, `ACC_PROFLIB` 2) and the musl stub string
  `Dynamic loading not supported`: OpenMP adds no new dlopen.
- `src/aneforge/whisper-aneforge.cpp` (new in 1.9.x) calls dlopen only under
  `__APPLE__ && __aarch64__`; a stub elsewhere.

## CPU features

- `ggml/CMakeLists.txt`: with `GGML_NATIVE=OFF` and a native default,
  `INS_ENB` is ON, so `GGML_SSE42`, `GGML_AVX`, `GGML_AVX2`, `GGML_BMI2`,
  `GGML_FMA`, `GGML_F16C` default ON. Without `GGML_CPU_ALL_VARIANTS` (needs
  `GGML_BACKEND_DL`) there is no runtime dispatch: the whisper filter needs an
  AVX2 CPU on amd64.
- m73x (Pentium G3220T, no AVX/AVX2/FMA/BMI2/F16C), mini build of the recipe
  with alpine 3.25.0 and ffmpeg 9.1 (`--disable-everything` plus the filter):
  ggml compiles with `-mavx2`. `-version` and `-h filter=whisper` run;
  `-f lavfi -i sine=d=3 -af whisper=model=ggml-tiny.en.bin` ends with
  `Illegal instruction`, exit 132. The rest of ffmpeg runs, the filter crashes
  without an error message, and the image's `-h filter=whisper` test passes
  on such a CPU.
- arm64: `ggml/src/ggml-cpu/CMakeLists.txt` adds `-march` with
  `GGML_NATIVE=OFF` only for `GGML_CPU_ARM_ARCH` (default empty) or
  `GGML_CPU_ALL_VARIANTS`. alpine 3.25.0 gcc on arm64 defaults to
  `-march=armv8-a` and defines `__ARM_FEATURE_FMA`, not `DOTPROD`,
  `MATMUL_INT8` or `SVE`: runs on every arm64 CPU, without dotprod and i8mm.

## 1.8.3 → 1.9.5, relevant for the build

- New: `ggml-backend-dl.{cpp,h}`, `libparakeet` (installed, not linked by
  libwhisper), `aneforge/`, `vitisai/` (only with `WHISPER_VITISAI`, OFF).
- `whisper.pc.in`: `libdir` from `CMAKE_INSTALL_FULL_LIBDIR`; with
  `-DCMAKE_INSTALL_LIBDIR=lib` still `/usr/local/lib`.

## Not checked

- Full image build of the slice.
- arm64 build and run (derived from code and compiler defaults only).
- Transcription on an AVX2 CPU.
