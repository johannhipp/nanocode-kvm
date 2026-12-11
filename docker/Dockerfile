# syntax=docker/dockerfile:1.7

# -----------------------------------------------------------------------------
# Stage 1a: Prebuilt nanocode release binary (fast default, linux/amd64)
# -----------------------------------------------------------------------------
FROM debian:bookworm-slim AS nanocode-release

ARG NANOCODE_RELEASE_TAG=latest
ARG TARGETARCH=amd64

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl gzip jq \
    && rm -rf /var/lib/apt/lists/*

RUN set -euo pipefail; \
    if [ "${TARGETARCH}" != "amd64" ]; then \
      echo "Prebuilt release binaries currently target amd64; use --target source for ${TARGETARCH}." >&2; \
      exit 1; \
    fi; \
    TAG="${NANOCODE_RELEASE_TAG}"; \
    if [ "${TAG}" = "latest" ]; then \
      TAG="$(curl -fsSL https://api.github.com/repos/nanocodexyz/nanocode/releases \
        | jq -r '[.[] | select(.tag_name | startswith("nanocode-cli-"))][0].tag_name')"; \
    fi; \
    test -n "${TAG}" && [ "${TAG}" != "null" ]; \
    BASE="https://github.com/nanocodexyz/nanocode/releases/download/${TAG}"; \
    curl -fsSL "${BASE}/nanocode-x86_64-unknown-linux-gnu.gz" -o /tmp/nanocode.gz; \
    curl -fsSL "${BASE}/SHA256SUMS" -o /tmp/SHA256SUMS; \
    EXPECTED="$(awk '/nanocode-x86_64-unknown-linux-gnu\.gz$/ {print $1}' /tmp/SHA256SUMS)"; \
    test -n "${EXPECTED}"; \
    echo "${EXPECTED}  /tmp/nanocode.gz" | sha256sum -c -; \
    gunzip -c /tmp/nanocode.gz > /usr/local/bin/nanocode; \
    chmod 0755 /usr/local/bin/nanocode; \
    rm -f /tmp/nanocode.gz /tmp/SHA256SUMS

# -----------------------------------------------------------------------------
# Stage 1b: Build nanocode from source (any architecture or pinned git ref)
# -----------------------------------------------------------------------------
FROM rust:bookworm AS nanocode-source

ARG NANOCODE_GIT_URL=https://github.com/nanocodexyz/nanocode
ARG NANOCODE_GIT_REF=

RUN apt-get update && apt-get install -y --no-install-recommends \
      pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*

RUN set -euo pipefail; \
    if [ -n "${NANOCODE_GIT_REF}" ]; then \
      cargo install --locked --root /opt/nanocode \
        --git "${NANOCODE_GIT_URL}" --rev "${NANOCODE_GIT_REF}" nanocode-cli; \
    else \
      cargo install --locked --root /opt/nanocode \
        --git "${NANOCODE_GIT_URL}" nanocode-cli; \
    fi

# -----------------------------------------------------------------------------
# Stage 2: Base runtime environment (hardened, non-root, tini PID 1)
# -----------------------------------------------------------------------------
FROM debian:bookworm-slim AS runtime-base

ARG USERNAME=agent
ARG USER_UID=1000
ARG USER_GID=1000
ARG WITH_NODE=1
ARG NODE_MAJOR=22
ARG WITH_PYTHON=1
ARG WITH_CHROMIUM=0
ARG WITH_POSTGRES=0

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      curl \
      file \
      git \
      gnupg \
      jq \
      less \
      openssh-client \
      patch \
      procps \
      ripgrep \
      tini \
      tmux \
      unzip \
      util-linux \
      xz-utils \
    && rm -rf /var/lib/apt/lists/*

# Optional: Python 3
RUN if [ "${WITH_PYTHON}" = "1" ]; then \
      apt-get update && apt-get install -y --no-install-recommends \
        python3 python3-venv python3-pip \
      && rm -rf /var/lib/apt/lists/*; \
    fi

# Optional: Node.js + corepack (pnpm/yarn)
RUN if [ "${WITH_NODE}" = "1" ]; then \
      curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | bash - \
      && apt-get install -y --no-install-recommends nodejs \
      && corepack enable \
      && rm -rf /var/lib/apt/lists/*; \
    fi

# Optional: Headless Chromium for browser/E2E verification
RUN if [ "${WITH_CHROMIUM}" = "1" ]; then \
      apt-get update && apt-get install -y --no-install-recommends \
        chromium fonts-liberation \
      && rm -rf /var/lib/apt/lists/*; \
    fi

# Optional: Unprivileged local PostgreSQL binaries (no daemon started by default)
RUN if [ "${WITH_POSTGRES}" = "1" ]; then \
      apt-get update && apt-get install -y --no-install-recommends \
        postgresql \
      && rm -rf /var/lib/apt/lists/*; \
    fi

RUN groupadd --gid "${USER_GID}" "${USERNAME}" \
    && useradd --uid "${USER_UID}" --gid "${USER_GID}" -m -s /bin/bash "${USERNAME}" \
    && mkdir -p /workspace \
    && chown "${USER_UID}:${USER_GID}" /workspace

COPY scripts/nanocode-task /usr/local/bin/nanocode-task
RUN chmod 0755 /usr/local/bin/nanocode-task

ENV HOME=/workspace/home \
    NANOCODE_HOME=/workspace/home/.nanocode \
    CHROMIUM_BIN=/usr/bin/chromium \
    CHROME_PATH=/usr/bin/chromium

WORKDIR /workspace
USER ${USER_UID}:${USER_GID}

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/bin/bash", "-ec", "umask 077; mkdir -p \"$HOME\" \"$NANOCODE_HOME\" /workspace/projects /workspace/runs; exec sleep infinity"]

# -----------------------------------------------------------------------------
# Final target: release (default)
# -----------------------------------------------------------------------------
FROM runtime-base AS release
COPY --from=nanocode-release /usr/local/bin/nanocode /usr/local/bin/nanocode
USER root
RUN ln -sf /usr/local/bin/nanocode /usr/local/bin/nc
USER 1000:1000

# -----------------------------------------------------------------------------
# Final target: source
# -----------------------------------------------------------------------------
FROM runtime-base AS source
COPY --from=nanocode-source /opt/nanocode/bin/nanocode /usr/local/bin/nanocode
USER root
RUN ln -sf /usr/local/bin/nanocode /usr/local/bin/nc
USER 1000:1000
