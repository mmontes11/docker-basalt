ARG CUDA_VERSION=13.5.1
ARG BASALT_VERSION=0.10.0
ARG BASALT_MODELS=qwen4exp;gemma4;museglimmer
ARG UV_VERSION=0.14.0
ARG HF_HUB_VERSION=0.36.2

FROM nvidia/cuda:${CUDA_VERSION}-devel-ubuntu24.04 AS builder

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

FROM nvidia/cuda:${CUDA_VERSION}-runtime-ubuntu24.04

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl libavcodec60 libavformat60 libavutil58 libswscale7 \
        python3 \
    && rm -rf /var/lib/apt/lists/*

# The hf CLI installs through uv: the tool environment lives at /opt/uv/tools
# and its executable at /usr/local/bin, both readable by the uid 1000 runtime
# user. The interpreter is the system's, as in the builder stage.
ARG UV_VERSION
ARG HF_HUB_VERSION
RUN curl -LsSf "https://astral.sh/uv/${UV_VERSION}/install.sh" -o /tmp/install-uv.sh \
    && UV_INSTALL_DIR=/opt/uv/bin sh /tmp/install-uv.sh \
    && rm -f /tmp/install-uv.sh \
    && UV_TOOL_DIR=/opt/uv/tools UV_TOOL_BIN_DIR=/usr/local/bin \
       UV_PYTHON=/usr/bin/python3 UV_PYTHON_PREFERENCE=only-system UV_PYTHON_DOWNLOADS=never \
       /opt/uv/bin/uv tool install "huggingface_hub==${HF_HUB_VERSION}"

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

ENTRYPOINT ["basalt"]