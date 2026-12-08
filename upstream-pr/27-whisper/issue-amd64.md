# whisper filter crashes on amd64 CPUs without AVX2

With `-DGGML_NATIVE=OFF`, ggml still enables AVX, AVX2, FMA, F16C and BMI2 by default. A static build has no runtime CPU dispatch, so the whisper filter needs AVX2 on amd64.

On a CPU without AVX2, `ffmpeg -h filter=whisper` works, a transcription with `ffmpeg -f lavfi -i sine=d=3 -af whisper=model=ggml-tiny.en.bin -f null -` ends with `Illegal instruction`.

Which do you prefer?

1. Note in the README that the whisper filter needs AVX2 on amd64.
2. Add `-DGGML_AVX=OFF -DGGML_AVX2=OFF -DGGML_FMA=OFF -DGGML_F16C=OFF -DGGML_BMI2=OFF`; the filter runs everywhere, but slower.

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
