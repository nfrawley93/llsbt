# syntax=docker/dockerfile:1

ARG CUDA_TAG=13.0.2
ARG CUDA_ARCH=120
ARG BASALT_MODELS="qwen4exp;qwen35;mistral5;museglimmer"
ARG BASALT_REPO="https://github.com/jesdga95/basalt.git"

# ------------------------------------------------------------------
# Stage 1: Compile Basalt from source (Blackwell sm_120)
# ------------------------------------------------------------------
FROM nvidia/cuda:${CUDA_TAG}-devel-ubuntu24.04 AS basalt-builder

ARG CUDA_ARCH
ARG BASALT_MODELS
ARG BASALT_REPO

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       build-essential \
       ca-certificates \
       cmake \
       git \
       ninja-build \
       python3 \
       python3-venv \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/basalt

RUN git clone --depth 1 "${BASALT_REPO}" . \
    && cmake -S . -B build -G Ninja \
       -DCMAKE_BUILD_TYPE=Release \
       -DCMAKE_CUDA_ARCHITECTURES="${CUDA_ARCH}" \
       -DBASALT_MODELS="${BASALT_MODELS}" \
    && cmake --build build -j"$(nproc)" \
    && mkdir -p /opt/basalt/bin \
    && cp -f build/bin/* /opt/basalt/bin/ 2>/dev/null || cp -f build/basalt* /opt/basalt/bin/ 2>/dev/null || true \
    && rm -rf build .git \
    && python3 -m venv /opt/basalt/.venv \
    && if [ -f requirements.txt ]; then /opt/basalt/.venv/bin/pip install --no-cache-dir -r requirements.txt; fi

# ------------------------------------------------------------------
# Stage 2: Layer onto llama-swap unified CUDA 13 image
# ------------------------------------------------------------------
FROM ghcr.io/mostlygeek/llama-swap:unified-cuda13

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates \
       python3 \
       python3-venv \
    && rm -rf /var/lib/apt/lists/*

COPY --from=basalt-builder /opt/basalt /opt/basalt

RUN chmod -R a+rX /opt/basalt \
    && mkdir -p /tmp/.cache/basalt \
    && chmod -R 1777 /tmp/.cache

ENV HOME="/tmp" \
    XDG_CACHE_HOME="/tmp/.cache" \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/basalt/.venv/bin:/opt/basalt/bin:${PATH}"
