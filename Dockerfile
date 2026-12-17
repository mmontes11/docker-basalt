ARG CUDA_TAG=13.4.3
ARG BASALT_VERSION=0.8.0
ARG BASALT_MODELS=qwen4exp
ARG HF_HUB_VERSION=2.8.0

FROM nvidia/cuda:${CUDA_TAG}-devel-ubuntu24.04 AS builder

ARG BASALT_VERSION
ARG BASALT_MODELS

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates cmake git python3 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/basalt
RUN git clone --depth 1 --branch "v${BASALT_VERSION}" \
        https://github.com/jesdga95/basalt.git .

RUN cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DBASALT_MODELS="${BASALT_MODELS}" \
    && UV_PYTHON=/usr/bin/python3 UV_PYTHON_PREFERENCE=only-system UV_PYTHON_DOWNLOADS=never \
       cmake --build build -j"$(nproc)"

FROM nvidia/cuda:${CUDA_TAG}-runtime-ubuntu24.04

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates libavcodec60 libavformat60 libavutil58 libswscale7 \
        python3 python3-venv \
    && rm -rf /var/lib/apt/lists/*

ARG HF_HUB_VERSION
RUN python3 -m venv /opt/hf \
    && /opt/hf/bin/pip install --no-cache-dir "huggingface_hub==${HF_HUB_VERSION}" \
    && ln -s /opt/hf/bin/hf /usr/local/bin/hf

WORKDIR /opt/basalt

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

RUN python3 -m compileall -q -j 0 --invalidation-mode unchecked-hash \
        /opt/basalt/serve /opt/basalt/tools /opt/basalt/.venv/lib

# The ubuntu base's own uid 1000 user gives way to basalt, which owns /data and
# nothing else: the tree under /opt/basalt stays root's.
RUN if getent passwd ubuntu >/dev/null; then userdel ubuntu && rm -rf /home/ubuntu; fi \
    && if getent group ubuntu >/dev/null; then groupdel ubuntu; fi \
    && groupadd --gid 1000 basalt \
    && useradd --uid 1000 --gid basalt --home-dir /data --no-create-home --shell /usr/sbin/nologin basalt \
    && mkdir -p /data /models \
    && chown basalt:basalt /data

ENV HOME=/data \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH=/opt/basalt/bin:$PATH

USER 1000:1000

EXPOSE 8080

ENTRYPOINT ["basalt", "serve", "--config", "/data/basalt_config.json", "--host", "0.0.0.0"]