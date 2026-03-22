FROM golang:1.24-bookworm AS nightshift-builder
ARG NIGHTSHIFT_VERSION

RUN GOBIN=/out go install github.com/marcus/nightshift/cmd/nightshift@${NIGHTSHIFT_VERSION}

FROM node:20-bookworm-slim
ARG NIGHTSHIFT_VERSION
ARG CODEX_VERSION
ARG COPILOT_VERSION

LABEL io.nightshift-yolo.nightshift-version=${NIGHTSHIFT_VERSION} \
  io.nightshift-yolo.codex-version=${CODEX_VERSION} \
  io.nightshift-yolo.copilot-version=${COPILOT_VERSION}

RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    bash \
    ca-certificates \
    curl \
    gh \
    git \
    gosu \
    openssh-client \
    passwd \
    procps \
    ripgrep \
    tini \
  && rm -rf /var/lib/apt/lists/*

RUN npm install -g @openai/codex@${CODEX_VERSION}
RUN npm install -g @github/copilot@${COPILOT_VERSION}

COPY --from=nightshift-builder /out/nightshift /usr/local/bin/nightshift
COPY docker/entrypoint.sh /usr/local/bin/nightshift-yolo-entrypoint
COPY docker/run-loop.sh /usr/local/bin/nightshift-yolo-loop

RUN chmod +x /usr/local/bin/nightshift-yolo-entrypoint /usr/local/bin/nightshift-yolo-loop \
  && mkdir -p /home/nightshift \
  && chmod 0777 /home/nightshift

ENV HOME=/home/nightshift
WORKDIR /workspace
ENTRYPOINT ["tini", "--", "nightshift-yolo-entrypoint"]
CMD ["nightshift-yolo-loop"]
