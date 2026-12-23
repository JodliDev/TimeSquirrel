# Build environment for build-linux-deb.sh: Debian + Flutter + the native toolchain
# the Linux desktop build and its plugins (nativeapi: GTK 3, X11, Xi) need.
FROM debian:bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl git unzip xz-utils file \
        clang cmake ninja-build pkg-config \
        libgtk-3-dev libx11-dev libxi-dev liblzma-dev libstdc++-12-dev \
        dpkg-dev imagemagick \
    && rm -rf /var/lib/apt/lists/*

ARG FLUTTER_VERSION=3.50.4
ENV FLUTTER_SDK=/usr/local/flutter
RUN git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_SDK"
ENV PATH="$FLUTTER_SDK/bin:$FLUTTER_SDK/bin/cache/dart-sdk/bin:${PATH}"

RUN git config --global --add safe.directory '*' \
    && flutter config --no-analytics --enable-linux-desktop \
    && flutter precache --linux
