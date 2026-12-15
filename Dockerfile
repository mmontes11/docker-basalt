# syntax=docker/dockerfile:1
#
# Container image for Basalt: the engine, the Python server and its venv on an
# NVIDIA CUDA 13 runtime, assembled from the pinned upstream release archive.
#
# Build:
#   docker build -t basalt .
#
# The host needs an NVIDIA Blackwell GPU (compute capability 12.0) and a driver
# of the R580 branch or newer; the GPU reaches the container through the NVIDIA
# container runtime. Building needs no GPU: the engine ships prebuilt in the
# archive and nothing runs CUDA during the build.
#
# The tree inside the image is the release archive's, with the venv installed:
# bin/, serve/, tools/, data/ and .venv/ under one top directory. A binary finds
# its install root as the directory above itself, and reads the expert profiles
# from <install root>/data/profiles, execs the python of <install root>/.venv
# for `basalt serve` and looks for the basalt-vision sidecar beside itself. The
# top directory is the same fixed path in both stages because the venv's own
# scripts name it absolutely.
#
# Mounts:
#   /data    basalt_config.json (v2; tools/migrations/config_v1_to_v2.py converts
#            an older file) and, since HOME is pinned there, the server's folder
#            per model under ~/.cache/basalt: its engine log and, when the
#            conversation disk tier is on, that tier
#   /models  the .basalt model files, named by their mount path in the config

ARG CUDA_TAG=13.4.3
ARG BASALT_VERSION=0.8.0
# SHA-256 of basalt-v<version>-linux-x64.tar.gz, listed in the release's
# release.json. Update it together with BASALT_VERSION: the build fails its
# digest check rather than package an unverified engine.
ARG BASALT_SHA256=f398fc998b1d54136c400684607c6e0ee2bb2c4169f179c700976c7da0da85bd
ARG UV_VERSION=0.11.11

# ------------------------------------------------------------------ build stage
# Downloads the release archive, checks its digest, unpacks it and builds the
# server's venv with uv on the image's /usr/bin/python3, which the final stage
# has at the same path: never on a Python uv would download, which the final
# stage does not copy. No CUDA toolkit here: nothing is compiled.
FROM ubuntu:24.04 AS builder

# Global ARGs reach the stage only when re-declared here.
ARG BASALT_VERSION
ARG BASALT_SHA256
ARG UV_VERSION

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl python3 \
    && rm -rf /var/lib/apt/lists/*

RUN curl -LsSf https://astral.sh/uv/${UV_VERSION}/install.sh | \
    env UV_INSTALL_DIR=/usr/local/bin sh

WORKDIR /opt/basalt
RUN curl -fsSL -o basalt.tar.gz \
        "https://github.com/jesdga95/basalt/releases/download/v${BASALT_VERSION}/basalt-v${BASALT_VERSION}-linux-x64.tar.gz" \
    && echo "${BASALT_SHA256}  basalt.tar.gz" | sha256sum -c - \
    && tar -xzf basalt.tar.gz --strip-components=1 \
    && rm basalt.tar.gz

RUN UV_PYTHON=/usr/bin/python3 UV_PYTHON_PREFERENCE=only-system UV_PYTHON_DOWNLOADS=never \
    uv sync --locked

# ----------------------------------------------------------------- final stage
FROM nvidia/cuda:${CUDA_TAG}-runtime-ubuntu24.04

# The base already carries cuBLAS, the one CUDA library the engine loads (the
# CUDA runtime is linked into it). python3 is what the venv's python points at;
# the FFmpeg libraries are loaded at run time for video input.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates libavcodec60 libavformat60 libavutil58 libswscale7 python3 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/basalt

# The runtime tree: the binaries, the server and the tools it imports, the data/
# the engine reads, the venv, and the licences.
COPY --from=builder /opt/basalt/.venv            /opt/basalt/.venv
COPY --from=builder /opt/basalt/bin              /opt/basalt/bin
COPY --from=builder /opt/basalt/serve            /opt/basalt/serve
COPY --from=builder /opt/basalt/tools            /opt/basalt/tools
COPY --from=builder /opt/basalt/data             /opt/basalt/data
COPY --from=builder /opt/basalt/pyproject.toml \
                  /opt/basalt/uv.lock \
                  /opt/basalt/
COPY --from=builder /opt/basalt/LICENSE \
                  /opt/basalt/THIRD_PARTY_LICENSES \
                  /opt/basalt/

ENV HOME=/data \
    PYTHONUNBUFFERED=1 \
    PATH=/opt/basalt/bin:$PATH

# Serve the config from the /data mount, bound to 0.0.0.0 so a mapped port
# reaches the server (loopback is the built-in default). Arguments given after
# the image name follow the entrypoint, e.g. --api-key KEY. The served port is
# server.port (8080) and the host mapping has to match it.
EXPOSE 8080

ENTRYPOINT ["basalt", "serve", "--config", "/data/basalt_config.json", "--host", "0.0.0.0"]