ARG ALPINE_VERSION=3.25.1

FROM alpine:${ALPINE_VERSION}

ENV HOME=/home/backup

RUN apk upgrade --no-cache \
    && apk add --no-cache \
      'busybox>=1.38.0-r12' \
      'busybox-binsh>=1.38.0-r12' \
      bash \
      ca-certificates \
      coreutils \
      curl \
      gzip \
      openssl \
      postgresql-client \
      'ssl_client>=1.38.0-r12' \
      tar \
      tzdata \
    && addgroup -S -g 65532 backup \
    && adduser -S -D -H -u 65532 -G backup -h /home/backup -s /sbin/nologin backup \
    && mkdir -p /backup /home/backup \
    && chown -R backup:backup /backup /home/backup \
    && chgrp backup /etc/ssl/certs /usr/local/share/ca-certificates \
    && chmod 0775 /etc/ssl/certs /usr/local/share/ca-certificates \
    && chmod g+rw /etc/ssl/certs/ca-certificates.crt

# This AIStor Client build includes the Go dependency updates required to address CVEs.
RUN set -eu; \
    release=11.0.1-edge; \
    case "$(apk --print-arch)" in \
      x86_64) arch=amd64; sha256=dd9b5cab9aaaacfe8173e5081eee6f60860c23231e5b9eb3bc107c7b7ad3f6c6 ;; \
      aarch64) arch=arm64; sha256=f37617108bca359433e102628214c212753e1db6da15d76604841b3d4fccce78 ;; \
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
