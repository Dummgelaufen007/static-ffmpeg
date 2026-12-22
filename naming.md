# Naming

| Variant        | Based on          | Adds                                                                    |
|----------------|-------------------|-------------------------------------------------------------------------|
| `Dockerfile`   | `upstream/master` | nothing, an unchanged copy                                              |
| `Dockerfile.0` | `Dockerfile`      | `runbook-for-cleaning.md` and new features: libopenmpt                  |
| `Dockerfile.1` | `Dockerfile.0`    | sources fetched with `ADD`                                              |
| `Dockerfile.2` | `Dockerfile.1`    | `runbook-to-parallelizing.md`                                           |
| `Dockerfile.3` | `Dockerfile.0`    | `runbook-for-caching.md`                                                |
| `Dockerfile.4` | `Dockerfile.3`    | `runbook-to-parallelizing.md`                                           |
