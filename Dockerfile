ARG ALPINE_VERSION=3.25

FROM alpine:${ALPINE_VERSION}

ENV HOME=/home/backup

RUN apk upgrade --no-cache \
    && apk add --no-cache \
      bash \
      ca-certificates \
      coreutils \
      curl \
      gzip \
      openssl \
      postgresql-client \
      tar \
      tzdata \
    && addgroup -S -g 65532 backup \
    && adduser -S -D -H -u 65532 -G backup -h /home/backup -s /sbin/nologin backup \
    && mkdir -p /backup /home/backup \
    && chown -R backup:backup /backup /home/backup \
    && chgrp backup /etc/ssl/certs /usr/local/share/ca-certificates \
    && chmod 0775 /etc/ssl/certs /usr/local/share/ca-certificates \
    && chmod g+rw /etc/ssl/certs/ca-certificates.crt

# MinIO AIStor Client release and upstream SHA-256 sums for each architecture.
RUN set -eu; \
    release=RELEASE.2026-09-19T15-24-59Z; \
    case "$(apk --print-arch)" in \
      x86_64) arch=amd64; sha256=83938eded435e7c28c397ece1dc590b2a79626dd9354aae2107060fec559ae2b ;; \
      aarch64) arch=arm64; sha256=20f9efeb4fe16bfef022d640a393f77c85b957c08b4c5987ecc42f9f2b98e82b ;; \
      *) echo "No AIStor Client binary for $(apk --print-arch)" >&2; exit 1 ;; \
    esac; \
    curl --fail --silent --show-error --location --retry 3 \
      "https://dl.min.io/aistor/mc/release/linux-${arch}/mc.${release}" \
      --output /tmp/mc; \
    printf '%s  /tmp/mc\n' "$sha256" | sha256sum -c -; \
    install -Dm755 /tmp/mc /usr/local/bin/mc; \
    rm /tmp/mc

USER backup
WORKDIR /backup

RUN mc --version && pg_dump --version

CMD ["bash"]
