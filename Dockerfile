ARG ALPINE_VERSION=latest\
    DENO_VERSION

FROM gcr.io/distroless/cc-debian13:latest AS cc

FROM tundrasoft/alpine:${ALPINE_VERSION} AS sym

# Triple COPY pattern for distroless glibc compatibility:
# This pattern extracts glibc and loader libraries from distroless to ensure
# proper compatibility with Deno's pre-built binaries which depend on glibc.
# Step 1: Extract ld-linux from distroless (dynamic linker)
COPY --from=cc --chown=root:root --chmod=755 /lib/*-linux-gnu/ld-linux-* /usr/local/lib/

RUN mkdir -p /tmp/lib \
    && ln -s /usr/local/lib/ld-linux-* /tmp/lib/

FROM tundrasoft/alpine:${ALPINE_VERSION}

LABEL maintainer="Abhinav A V <36784+abhai2k@users.noreply.github.com>" \
      org.opencontainers.image.title="Deno Runtime on Alpine Linux" \
      org.opencontainers.image.description="Lightweight, secure Deno runtime image built on Alpine Linux with S6 overlay, comprehensive permissions management, and developer-friendly utilities" \
      org.opencontainers.image.vendor="TundraSoft" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.url="https://github.com/TundraSoft/deno" \
      org.opencontainers.image.documentation="https://github.com/TundraSoft/deno/blob/main/README.md" \
      org.opencontainers.image.source="https://github.com/TundraSoft/deno.git"

ARG DENO_VERSION \
  TARGETPLATFORM

ENV DENO_DIR=/deno-dir\
    DENO_VERSION=${DENO_VERSION}\
    DENO_NO_UPDATE_CHECK=1\
    ALLOW_ALL=\
    ALLOW_ENV=\
    ALLOW_FFI=\
    ALLOW_HRTIME=\
    ALLOW_NET=1\
    ALLOW_RUN=\
    ALLOW_SYS=\
    ALLOW_READ=\
    ALLOW_WRITE=\
    UNSTABLE=\
    DENO_NO_LOCK=\
    DEBUG=\
    WATCH=\
    S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0\
    S6_KILL_FINISH_MAXTIME=5000\
    FILE=\
    TASK=\
    LD_LIBRARY_PATH="/usr/local/lib:/lib:/lib64"

# Service Supervision Configuration (S6 Overlay):
# S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0: Infinite startup wait time - prevents premature service timeout.
# S6_KILL_FINISH_MAXTIME=5000: Grace period (milliseconds) for graceful shutdown before hard kill.

# Only these: the folder also has OpenSSL and zlib for glibc, which would hide
# the musl ones that apk and wget use, through LD_LIBRARY_PATH.
COPY --from=cc --chown=root:root --chmod=755 \
  /lib/*-linux-gnu/ld-linux-* \
  /lib/*-linux-gnu/libanl.so.1 \
  /lib/*-linux-gnu/libc.so.6 \
  /lib/*-linux-gnu/libdl.so.2 \
  /lib/*-linux-gnu/libgcc_s.so.1 \
  /lib/*-linux-gnu/libm.so.6 \
  /lib/*-linux-gnu/libmvec.so.1 \
  /lib/*-linux-gnu/libnsl.so.1 \
  /lib/*-linux-gnu/libnss_*.so.2 \
  /lib/*-linux-gnu/libpthread.so.0 \
  /lib/*-linux-gnu/libresolv.so.2 \
  /lib/*-linux-gnu/librt.so.1 \
  /lib/*-linux-gnu/libutil.so.1 \
  /usr/local/lib/
COPY --from=sym --chown=root:root --chmod=755 /tmp/lib /lib
COPY --from=sym --chown=root:root --chmod=755 /tmp/lib /lib64

# The base image is as old as the release archive of Alpine, so bring in the fixes since.
RUN set -eux; \
  apk upgrade --no-cache; \
  case "${TARGETPLATFORM}" in \
  "linux/amd64"|"linux/x86_64") export DENO_ARCH="x86_64-unknown-linux-gnu" ;; \
  "linux/arm64"|"linux/arm/v8") export DENO_ARCH="aarch64-unknown-linux-gnu" ;; \
  "linux/arm/v7") echo "ERROR: Deno does not provide pre-built binaries for 32-bit ARM (armv7). Only x86_64 and arm64 are supported." && exit 1 ;; \
  *) echo "Unsupported platform: ${TARGETPLATFORM}" ; exit 1 ;; \
  esac; \
  wget -qO /tmp/deno.zip https://github.com/denoland/deno/releases/download/v${DENO_VERSION}/deno-${DENO_ARCH}.zip; \
  unzip -q -d /tmp /tmp/deno.zip 'deno'; \
  mv /tmp/deno /bin/; \
  mkdir -p ${DENO_DIR}; \
  chmod 0755 /bin/deno; \
  setgroup /bin/deno ${DENO_DIR}; \
  rm -rf /tmp/*;


COPY /rootfs /

# nosemgrep: dockerfile.security.missing-user.missing-user
HEALTHCHECK --interval=60s --timeout=10s --start-period=30s CMD ["/usr/bin/healthcheck.sh"]

WORKDIR /app
