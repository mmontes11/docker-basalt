# docker-basalt

Docker image for [Basalt](https://github.com/jesdga95/basalt), the local LLM inference engine optimized for NVIDIA Blackwell GPUs. Used in [k8s-ai](https://github.com/mmontes11/k8s-ai/tree/main/infrastructure/basalt)

## Features

- **Blackwell (sm_120)**: built for compute capability 12.0; needs an NVIDIA driver of the R580 branch or newer
- **CUDA 13**: `nvidia/cuda:13.4.3` runtime base, cuBLAS included
- **Pinned source build**: the engine is compiled from the pinned upstream release's source, with the `qwen4exp` and `gemma4` shapes (`BASALT_MODELS`, the two Qwen4-35B-A3B and Gemma 4 26B A4B run on) unless overridden; override with a semicolon list of the upstream architecture ids, or `all` at the cost of build time; no GPU is needed to build
- **hf CLI built in**: the image carries `hf`, so an init script — run by an init container, as in the homelab manifests — can download the model packs before the server starts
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
  ghcr.io/mmontes11/basalt:v0.8.0 \
  serve --host 0.0.0.0 --config /config/basalt_config.json
```

- The entrypoint is bare `basalt`: the `serve` subcommand and its flags are given at runtime, as above; arguments after them follow through, e.g. `--api-key KEY`.
- `/config` holds `basalt_config.json` (config v2) and, optionally, `init.sh`: the image does not run the init script itself — in the homelab an init container runs it, downloading the model packs with the image's `hf` CLI before the server starts.
- `/data` is where `HOME` points: the server's per-model folder under `~/.cache/basalt`. Point the config's `totals-file` here, as the default (beside the config) cannot be written on the read-only `/config` mount.
- `/models` holds the `.basalt` model packs; the config names them by their mount path. The mount is writable, so the init script can download into it.
- The served port is `server.port` (8080) and the mapped host port has to match.

## Updating

Renovate bumps `BASALT_VERSION` in the `Dockerfile` against the upstream releases; the source of that tag is what gets compiled.

Pushing to `main` with a changed `BASALT_VERSION` tags the repo, builds the image, pushes `ghcr.io/mmontes11/basalt:v<version>` and `:latest`, and creates a GitHub Release. Pull requests get a build-only CI run.
