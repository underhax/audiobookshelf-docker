FROM ghcr.io/advplyr/audiobookshelf:3.0.1@sha256:75bb72d40f0bc36791f24c3a1aef95cd4ddab3e1e39ad5eab9ea4fca91a9ef69 AS donor

FROM donor AS runtime-extractor

SHELL ["/bin/ash", "-o", "pipefail", "-c"]

RUN set -eu && \
    mkdir -p /out/app \
             /out/config \
             /out/metadata \
             /out/audiobooks \
             /out/etc/ssl \
             /out/lib \
             /out/usr/bin \
             /out/usr/lib \
             /out/usr/local/bin \
             /out/usr/local/lib/nusqlite3 \
             /out/tmp \
             /out/run && \
    chmod 0755 /out/app \
               /out/config \
               /out/metadata \
               /out/audiobooks \
               /out/etc \
               /out/etc/ssl \
               /out/lib \
               /out/usr \
               /out/usr/bin \
               /out/usr/lib \
               /out/usr/local \
               /out/usr/local/bin \
               /out/usr/local/lib \
               /out/usr/local/lib/nusqlite3 && \
    chmod 1777 /out/tmp \
               /out/run && \
    cp -a /app/. /out/app/ && \
    rm -rf /out/app/server /out/app/dist-server/.tsbuildinfo /out/app/package-lock.json && \
    chown -R 0:0 /out/app && \
    find /out/app -type d -exec chmod 0755 {} + && \
    find /out/app -type f ! -name '*.node' ! -name '*.so' ! -name '*.so.*' -exec chmod 0444 {} + && \
    find /out/app -type f \( -name '*.node' -o -name '*.so' -o -name '*.so.*' \) -exec chmod 0555 {} + && \
    mkdir -p /out/app/client-react/.next/cache && \
    chmod 1777 /out/app/client-react/.next/cache && \
    cp -L /usr/local/bin/node /out/usr/local/bin/node && \
    chmod 0555 /out/usr/local/bin/node && \
    cp -L /usr/bin/ffmpeg /out/usr/bin/ffmpeg && \
    chmod 0555 /out/usr/bin/ffmpeg && \
    cp -L /usr/bin/ffprobe /out/usr/bin/ffprobe && \
    chmod 0555 /out/usr/bin/ffprobe && \
    cp -L /usr/local/lib/nusqlite3/libnusqlite3.so /out/usr/local/lib/nusqlite3/libnusqlite3.so && \
    chmod 0555 /out/usr/local/lib/nusqlite3/libnusqlite3.so && \
    if [ -f /etc/ssl/openssl.cnf ]; then \
      cp -L /etc/ssl/openssl.cnf /out/etc/ssl/openssl.cnf && \
      chmod 0444 /out/etc/ssl/openssl.cnf; \
    fi && \
    for p in /etc/ld-musl-*.path; do \
      if [ -f "$p" ]; then \
        cp -L "$p" "/out/etc/$(basename "$p")" && \
        chmod 0444 "/out/etc/$(basename "$p")"; \
      fi; \
    done && \
    for l in /lib/ld-musl-*.so.1 /lib/libc.musl-*.so.1; do \
      if [ -e "$l" ]; then \
        cp -L "$l" "/out/lib/$(basename "$l")" && \
        chmod 0555 "/out/lib/$(basename "$l")"; \
      fi; \
    done && \
    { \
      printf '%s\n' /out/usr/local/bin/node /out/usr/bin/ffmpeg /out/usr/bin/ffprobe; \
      find /out -type f \( -name '*.node' -o -name '*.so' -o -name '*.so.*' \); \
    } | sort -u | while IFS= read -r elf; do \
      ldd "$elf" 2>/dev/null || true; \
    done | awk '/^\t\/|=> \// { for (i=1; i<=NF; i++) { if ($i ~ /^\//) { sub(/\(.*/, "", $i); print $i } } }' | sort -u | while IFS= read -r lib; do \
      case "$lib" in \
        /out/*) continue ;; \
      esac; \
      if [ -f "$lib" ] && [ ! -e "/out$lib" ]; then \
        destdir="/out$(dirname "$lib")"; \
        mkdir -p "$destdir" && \
        cp -L "$lib" "$destdir/" && \
        chmod 0755 "$destdir" && \
        chmod 0555 "$destdir/$(basename "$lib")"; \
      fi; \
    done && \
    chown -R 0:0 /out && \
    find /out -perm /6000 -type f -exec chmod a-s {} + && \
    test -x /out/usr/local/bin/node && \
    test -x /out/usr/bin/ffmpeg && \
    test -x /out/usr/bin/ffprobe && \
    test -f /out/usr/local/lib/nusqlite3/libnusqlite3.so && \
    test -f /out/app/node_modules/sqlite3/build/Release/node_sqlite3.node

FROM --platform=$BUILDPLATFORM golang:1.27.5-alpine3.25@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS go-builder

ARG TARGETOS
ARG TARGETARCH

WORKDIR /build

COPY go.mod ./
COPY probe/ ./probe/

RUN mkdir -p /out/etc/ssl/certs && \
    chmod 0755 /out/etc /out/etc/ssl /out/etc/ssl/certs && \
    cp /etc/ssl/certs/ca-certificates.crt /out/etc/ssl/certs/ca-certificates.crt && \
    chmod 0444 /out/etc/ssl/certs/ca-certificates.crt && \
    ln -s certs/ca-certificates.crt /out/etc/ssl/cert.pem && \
    CGO_ENABLED=0 GOOS="${TARGETOS}" GOARCH="${TARGETARCH}" go build -ldflags="-s -w" -trimpath -o /out/probe ./probe

FROM scratch AS final

ENV PATH="/usr/local/bin:/usr/bin" \
    HOME="/tmp" \
    PORT="80" \
    NODE_ENV="production" \
    CONFIG_PATH="/config" \
    METADATA_PATH="/metadata" \
    SOURCE="docker" \
    REACT_CLIENT_PATH="/app/client-react" \
    NUSQLITE3_DIR="/usr/local/lib/nusqlite3" \
    NUSQLITE3_PATH="/usr/local/lib/nusqlite3/libnusqlite3.so" \
    FFMPEG_PATH="/usr/bin/ffmpeg" \
    FFPROBE_PATH="/usr/bin/ffprobe" \
    SKIP_BINARIES_CHECK="1" \
    SSL_CERT_FILE="/etc/ssl/certs/ca-certificates.crt" \
    ROUTER_BASE_PATH="/audiobookshelf"

WORKDIR /app

COPY --from=runtime-extractor /out/ /
COPY --from=go-builder /out/etc/ssl /etc/ssl
COPY --from=go-builder --chmod=0555 /out/probe /usr/local/bin/probe

EXPOSE 80

ENTRYPOINT ["/usr/local/bin/node"]
CMD ["dist-server/index.js"]
