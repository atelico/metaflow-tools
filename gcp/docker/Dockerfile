# CUDA 12.8+ is required to emit sm_120 kernels for the Blackwell (RTX PRO 6000)
# g4 node pools. The toolkit version in this build stage gates arch support in
# flash-attn's setup.py, so downgrading below 12.8 silently drops Blackwell kernels.
# 12.9 is used rather than 12.8 because the cu128 wheel index stops at torch 2.11,
# while cu129 still carries current releases.
#
# Ubuntu 24.04 ships Python 3.12 as the system python3, so python3-dev/python3-pip
# are 3.12 and no deadsnakes PPA is needed. On 22.04 the PPA installed a 3.12 binary
# that nothing used — python3 stayed 3.10 and every pip install landed there.
FROM nvidia/cuda:12.9.1-devel-ubuntu24.04

LABEL maintainer="Hugging Face"

# Every ARG in scope becomes part of each subsequent RUN's cache key, whether or
# not that RUN uses it. Version ARGs are therefore declared immediately above the
# layer that consumes them — declaring them all at the top means bumping any one
# package invalidates apt and torch too, costing a ~25min rebuild for a one-line
# change. Keep new ARGs next to their consumer.
ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get -y upgrade --only-upgrade systemd openssl cryptsetup && \
    apt-get install -y \
    build-essential \
    bzip2 \
    curl \
    git \
    git-lfs \
    tar \
    gcc \
    g++ \
    cmake \
    libprotobuf-dev \
    libaio-dev \
    protobuf-compiler \
    python3-dev \
    python3-pip \
    libsndfile1-dev \
    ffmpeg \
    && apt-get clean autoremove --yes \
    && rm -rf /var/lib/{apt,dpkg,cache,log}

# Ubuntu 24.04 marks the system interpreter externally-managed (PEP 668), which
# makes pip refuse global installs. A container has no other consumer of this
# interpreter, so opt out rather than layer a venv on top.
ENV PIP_BREAK_SYSTEM_PACKAGES=1

# Update pip. --ignore-installed is required because Ubuntu's python3-pip is
# dpkg-managed and ships no RECORD file, so pip cannot uninstall itself to
# upgrade. This installs the new pip into /usr/local, which precedes the
# distro copy on PATH.
RUN pip install --upgrade --ignore-installed pip

# torch is held at 2.9.1 because that is the newest release with a prebuilt
# flash-attn wheel (see FLASH_ATTN_WHEEL below). Building flash-attn from source
# instead costs hours of nvcc; nothing here needs a torch newer than 2.9.
ARG CUDA="cu129"
ARG PYTORCH="2.9.1"
ARG TORCHVISION="0.24.1"
ARG TORCHAUDIO="2.9.1"

# Install latest release PyTorch (PyTorch must be installed before any DeepSpeed c++/cuda ops.)
RUN pip install --no-cache-dir -U \
    torch==${PYTORCH} \
    torchvision==${TORCHVISION} \
    torchaudio==${TORCHAUDIO} \
    --index-url https://download.pytorch.org/whl/${CUDA}

# ninja is kept for DeepSpeed, which JIT-compiles its ops at runtime.
RUN pip install --no-cache-dir packaging ninja

# Prebuilt flash-attn wheel. Upstream publishes these only up to torch 2.10, and
# the cu12 variants only up to torch 2.9 — which is why PYTORCH is held at 2.9.1.
# Building from source instead takes hours of nvcc for the sm_80/sm_120 kernels.
# FLASH_ATTN_WHEEL interpolates FLASH_ATTN, so it must stay below it.
ARG FLASH_ATTN="2.8.3"
ARG FLASH_ATTN_WHEEL="https://github.com/Dao-AILab/flash-attention/releases/download/v${FLASH_ATTN}/flash_attn-${FLASH_ATTN}+cu12torch2.9cxx11abiTRUE-cp312-cp312-linux_x86_64.whl"

# FlashAttnV2, from the prebuilt wheel rather than source. The wheel must match
# the installed torch minor version and ABI exactly or the extension fails to load.
RUN pip install --no-cache-dir "${FLASH_ATTN_WHEEL}"

ARG TRANSFORMERS="5.4.0"
# 0.28.0 imports cached_download from huggingface_hub, which 1.x removed — any
# `import diffusers` raises ImportError. 0.39.0 declares huggingface-hub<2.0,>=0.34.0.
ARG DIFFUSERS="0.39.0"
ARG PEFT="0.18.0"
ARG TRL="1.0.0"
ARG BITSANDBYTES="0.46.1"
ARG DATASETS="4.8.4"
ARG ACCELERATE="1.9.0"
ARG EVALUATE="0.4.2"
ARG SENTENCE_TRANSFORMERS="5.3.0"
ARG DEEPSPEED="0.19.3"
ARG WANDB="0.21.1"

# Install Hugging Face Libraries
RUN pip install --upgrade --no-cache-dir \
    transformers[sklearn,sentencepiece,vision]==${TRANSFORMERS} \
    diffusers==${DIFFUSERS} \
    datasets==${DATASETS} \
    accelerate==${ACCELERATE} \
    evaluate==${EVALUATE} \
    peft==${PEFT} \
    trl==${TRL} \
    sentence-transformers==${SENTENCE_TRANSFORMERS} \
    deepspeed==${DEEPSPEED} \
    bitsandbytes==${BITSANDBYTES} \
    tensorboard \
    jupyter notebook \
    wandb==${WANDB}

ARG HYDRA_CORE="1.3.1"
ARG OMEGACONF="2.3.0"

# Install Config Dependenceis
RUN pip install --upgrade --no-cache-dir \
	hydra-core==${HYDRA_CORE} \
	omegaconf==${OMEGACONF}


# Install Google Cloud Dependencies. Kept after the Hugging Face block so that
# its resolution of shared transitive deps wins, as verified.
RUN pip install --upgrade --no-cache-dir \
    google-cloud-storage \
    google-cloud-bigquery \
    google-cloud-aiplatform \
    google-cloud-pubsub \
    google-cloud-logging

# boto3 releases near-daily, so this pin will go stale faster than the rest of
# the file. It is pinned anyway for reproducibility; bump it deliberately.
ARG BOTO3="1.43.78"

# Install AWS Dependencies. boto3 pulls botocore, jmespath and s3transfer.
RUN pip install --upgrade --no-cache-dir boto3==${BOTO3}

ARG LLGUIDANCE="1.7.6"

# Install LLGuidance
RUN pip install --upgrade --no-cache-dir llguidance==${LLGUIDANCE}

ARG HUGGINGFACE_HUB="1.23.0"
ARG HF_XET="1.5.1"

# Install Hugginface Hub
RUN pip install --upgrade --no-cache-dir \
    huggingface_hub==${HUGGINGFACE_HUB} \
    hf-xet==${HF_XET}

# Symlink python3 → python for Metaflow
RUN ln -s $(which python3) /usr/bin/python

# GKE injects the host driver (libcuda.so, libnvidia-ml.so, nvidia-smi) into
# /usr/local/nvidia at container start. The ubuntu22.04 CUDA base images put
# that on LD_LIBRARY_PATH and PATH; the 12.9 ubuntu24.04 base does not, so
# without this torch cannot load the driver and silently falls back to CPU.
# Keep these last — they are config-only and do not invalidate earlier layers.
ENV LD_LIBRARY_PATH=/usr/local/nvidia/lib:/usr/local/nvidia/lib64:${LD_LIBRARY_PATH}
ENV PATH=/usr/local/nvidia/bin:${PATH}
