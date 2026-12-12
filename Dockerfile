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

# This AIStor Client build includes dependency fixes missing from the stable hotfix.
RUN set -eu; \
    release=11.0.0-edge; \
    case "$(apk --print-arch)" in \
      x86_64) arch=amd64; sha256=9070424613153b75127e166b23ca24974a5fd3752315f3b1ae5b81e51ac3ea20 ;; \
      aarch64) arch=arm64; sha256=b04077483eb2c60019b1aae8f7c7fdca153be1fb3fc0a467e6c14c4cf7af5585 ;; \
      *) echo "No AIStor Client binary for $(apk --print-arch)" >&2; exit 1 ;; \
    esac; \
    curl --fail --silent --show-error --location --retry 3 \
      "https://dl.min.io/products/ac/edge/${release}/linux-${arch}/mc" \
      --output /tmp/mc; \
    printf '%s  /tmp/mc\n' "$sha256" | sha256sum -c -; \
    install -Dm755 /tmp/mc /usr/local/bin/mc; \
    rm /tmp/mc

USER backup
WORKDIR /backup

RUN mc --version && pg_dump --version

CMD ["bash"]
