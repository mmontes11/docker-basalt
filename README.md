# docker-basalt

Docker image for [Basalt](https://github.com/jesdga95/basalt), the local LLM inference engine optimized for NVIDIA Blackwell GPUs, to be used as a [Pod of my homelab](https://github.com/mmontes11/k8s-ai)

## Features

- **Blackwell (sm_120)**: built for compute capability 12.0; needs an NVIDIA driver of the R580 branch or newer
- **CUDA 13**: `nvidia/cuda:13.4.3` runtime base, cuBLAS included
- **Pinned release**: the engine ships prebuilt in the upstream release archive, verified by SHA-256 at build time; nothing is compiled and no GPU is needed to build
- **OpenAI and Anthropic APIs**: the server speaks both, plus a web console, Prometheus `/metrics` and an OpenAPI document at `/openapi.json`

## Installation

```bash
docker pull ghcr.io/mmontes11/basalt:v0.8.0
```

## Running

```bash
docker run -d \
  --name basalt \
  --runtime=nvidia -e NVIDIA_VISIBLE_DEVICES=all \
  -v "$PWD/appdata/basalt:/data" \
  -v "$PWD/models:/models" \
  -p 8080:8080 \
  ghcr.io/mmontes11/basalt:v0.8.0
```

- `/data` holds `basalt_config.json` (config v2) and, since `HOME` is pinned there, the server's per-model folder under `~/.cache/basalt`.
- `/models` holds the `.basalt` model packs; the config names them by their mount path.
- The served port is `server.port` (8080) and the mapped host port has to match. Arguments after the image name follow the entrypoint, e.g. `--api-key KEY`.

## Updating

Renovate bumps `BASALT_VERSION` in the `Dockerfile` against the upstream releases. Update `BASALT_SHA256` with it — the digest of `basalt-v<version>-linux-x64.tar.gz` is listed in the release's `release.json` — or the build fails its digest check.

Pushing to `main` with a changed version tags the repo, builds the image, pushes `ghcr.io/mmontes11/basalt:v<version>` and `:latest`, and creates a GitHub Release. Pull requests get a build-only CI run.