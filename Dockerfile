FROM docker.io/devkitpro/devkita64:20260219@sha256:1fc388c3a0d34bd2045a6dadcb1020e069d5f876a187fd705de14b4440c00282

ARG DEVKITA64_GCC_VERSION=16.1.0
ARG LIBOUNCE_VERSION=20261127
ARG LIBOUNCE_SHA256=5801b39badad7aa0444af3249dc43f84679c4ac61e9da9dcc9abffaad5b35d81
ARG OUNCEVK_VERSION=20261123.1
ARG OUNCEVK_SHA256=c2ee3f72e5d30e745eff5b82efdaeac1ffdcfd590a1cf63bac9ecc6f9507654a
ARG LIBKAIHEN_VERSION=20261128.1
ARG LIBKAIHEN_SHA256=b809935400023fdd923a23d321422d9614d2e539ae4bb4f656568ded5039918e

RUN dkp-pacman -Sy --noconfirm devkitA64 && \
    /opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcc -dumpfullversion | grep -qx "$DEVKITA64_GCC_VERSION"

RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates ccache curl git ninja-build perl python3 zip zstd && \
    rm -rf /var/lib/apt/lists/*

RUN set -eu; \
    mkdir /tmp/ounce && cd /tmp/ounce; \
    fetch() { \
        curl -fsSLO "https://github.com/ouncebrew/$1/releases/download/$2/$3"; \
        echo "$4  $3" | sha256sum -c -; \
    }; \
    fetch libounce "$LIBOUNCE_VERSION" "libounce-$LIBOUNCE_VERSION-1-any.pkg.tar.zst" "$LIBOUNCE_SHA256"; \
    fetch ouncevk "$OUNCEVK_VERSION" "ouncevk-$OUNCEVK_VERSION-1-any.pkg.tar.zst" "$OUNCEVK_SHA256"; \
    fetch kaihen "$LIBKAIHEN_VERSION" "libkaihen-$LIBKAIHEN_VERSION-1-any.pkg.tar.zst" "$LIBKAIHEN_SHA256"; \
    dkp-pacman -U --noconfirm --needed ./*.pkg.tar.zst; \
    cd / && rm -rf /tmp/ounce; \
    dkp-pacman -Q libounce ouncevk libkaihen

COPY packages.lock /opt/packages.lock
RUN dkp-pacman -Q | diff -u /opt/packages.lock -

ENV DEVKITPRO=/opt/devkitpro
