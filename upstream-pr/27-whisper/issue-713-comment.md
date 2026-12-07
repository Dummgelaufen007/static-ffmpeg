The link failure comes from `whisper.pc`: its `Libs` line puts `-lwhisper` after the ggml archives and leaves out `-lggml-cpu`. This makes ffmpeg's configure pass:

```
RUN sed -i 's/^Libs:.*/Libs: -L${libdir} -lwhisper -lggml -lggml-cpu -lggml-base -lstdc++ -lm -fopenmp/' /usr/local/lib/pkgconfig/whisper.pc
```

*Research and wording by Claude (Anthropic), directed and reviewed by me.*
