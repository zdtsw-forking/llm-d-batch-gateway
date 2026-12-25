# PR Build Validation

This repository builds three Konflux images on every relevant pull request:

- API server
- Processor
- Garbage collector

Each job builds the exact Konflux `Dockerfile`, verifies `go.sum`, checks that the image runs as UID/GID `1001:1001`, and runs the shared `migrate --help` startup smoke test.

The Konflux pipeline defaults to `linux/x86_64` and is not hermetic. Operator reconciliation is not covered here; that path belongs to `llm-d-batch-gateway-operator`.

Local validation:

```bash
CONTAINER_TOOL=podman ./scripts/validate-build.sh all
```
