# Fix the libxavs2 crash on x86_64 since the assembler was enabled

Since #877, the libxavs2 encoder crashes on x86_64, and the libdavs2 test after it has no stream to decode. Output of my [function test](https://github.com/Dummgelaufen007/static-ffmpeg/blob/0253999a7cdf8034c4e61e3bfbec240cd70c7c1b/functest.sh#L185-L186) for `mwader/static-ffmpeg:latest`:

```
FAIL    libxavs2
    | functest.sh: line 49: 169485 Segmentation fault      (core dumped) "$ROOT/ffmpeg" "${FF[@]}" "$@"
FAIL    libdavs2
    | [out#0/null @ 0x7eb7036bb940] Output file does not contain any stream
```

The configure scripts of xavs2 and davs2 assume a 32 byte aligned stack on x86 ([xavs2](https://github.com/pkuvcl/xavs2/blob/1.4/build/linux/configure#L865-L867), [davs2](https://github.com/pkuvcl/davs2/blob/1.7/build/linux/configure#L833-L835)); callers and musl's threads only guarantee 16, and the AVX2 code crashes on an aligned store. This PR sets the boundary to 16 bytes.

Tested on x86_64: both test lines pass.

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
