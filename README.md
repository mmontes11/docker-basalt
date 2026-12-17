# docker-basalt

Docker image for [Basalt](https://github.com/jesdga95/basalt), the local LLM inference engine optimized for NVIDIA Blackwell GPUs, to be used as a [Pod of my homelab](https://github.com/mmontes11/k8s-ai)

## Features

- **Blackwell (sm_120)**: built for compute capability 12.0; needs an NVIDIA driver of the R580 branch or newer
- **CUDA 13**: `nvidia/cuda:13.4.3` runtime base, cuBLAS included
- **Pinned source build**: the engine is compiled from the pinned upstream release's source, with only the `qwen4exp` shape (`BASALT_MODELS`, the one Qwen4-35B-A3B runs on) unless overridden; no GPU is needed to build
- **hf CLI built in**: the image carries `hf`, so an `init.sh` on the config mount can download the model packs before the server starts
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
  -v "$PWD/config:/config" \
  -v "$PWD/appdata/basalt:/data" \
  -v "$PWD/models:/models" \
  -p 8080:8080 \
  ghcr.io/mmontes11/basalt:v0.8.0
```

- `/config` holds `basalt_config.json` (config v2) and, optionally, `init.sh`: the entrypoint runs the init script first — where the model packs get downloaded, with the image's `hf` CLI — and then serves the config.
- `/data` is where `HOME` points: the server's per-model folder under `~/.cache/basalt`. Point the config's `totals-file` here, as the default (beside the config) cannot be written on the read-only `/config` mount.
- `/models` holds the `.basalt` model packs; the config names them by their mount path. The mount is writable, so `init.sh` can download into it.
- The served port is `server.port` (8080) and the mapped host port has to match. Arguments after the image name follow the entrypoint, e.g. `--api-key KEY`.

## Updating

Renovate bumps `BASALT_VERSION` in the `Dockerfile` against the upstream releases; the source of that tag is what gets compiled.

Pushing to `main` rebuilds when `BASALT_VERSION` or the image recipe (`Dockerfile`, `entrypoint.sh`) changed since the last release tag: it re-tags the repo, pushes `ghcr.io/mmontes11/basalt:v<version>` and `:latest`, and creates or replaces the GitHub Release. Pull requests get a build-only CI run.