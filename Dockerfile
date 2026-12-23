# syntax=docker/dockerfile:1
ARG NODE_VERSION=26.13.1


# The outputs of the server, client and webapp stages are the same for every architecture, so they are built only once,
# on the architecture of the build machine
FROM --platform=$BUILDPLATFORM node:${NODE_VERSION}-alpine AS server

RUN mkdir -p /server
WORKDIR /server

RUN --mount=type=bind,source=server/package.json,target=package.json \
    --mount=type=bind,source=server/package-lock.json,target=package-lock.json \
    --mount=type=cache,target=/root/.npm \
    npm ci

COPY ./server .
RUN npm run build

FROM --platform=$BUILDPLATFORM debian:latest AS flutter

# install all needed stuff
RUN apt-get update
RUN apt-get install -y curl git unzip

# define variables
ARG FLUTTER_SDK=/usr/local/flutter
ARG FLUTTER_VERSION=3.50.4

# clone only the specific version of flutter
RUN git clone --depth 1 --branch $FLUTTER_VERSION https://github.com/flutter/flutter.git $FLUTTER_SDK

# setup the flutter path as an enviromental variable
ENV PATH="$FLUTTER_SDK/bin:$FLUTTER_SDK/bin/cache/dart-sdk/bin:${PATH}"

RUN mkdir -p /client
WORKDIR /client

COPY ./client .

RUN flutter clean
RUN flutter pub get

# Compiles web/worker.dart to web/drift_worker.js, which is not in git. In its own stage, because build_runner also
# rewrites other generated files
FROM flutter AS worker
RUN dart run build_runner build --release --build-filter=web/drift_worker.js

FROM flutter AS client
COPY --from=worker /client/web/drift_worker.js ./web/drift_worker.js
# The GitHub workflow passes secrets-prod.json as a build secret. Without it, the file has to be in client/
RUN --mount=type=secret,id=secrets_prod,target=/client/secrets-prod.json \
    flutter build web --web-content-hash --no-web-resources-cdn -t ./lib/main.dart --output-dir=./static --dart-define-from-file=secrets-prod.json

# Adds the service worker that makes the web app available offline (needs to know all files of the build)
FROM --platform=$BUILDPLATFORM node:${NODE_VERSION}-alpine AS webapp

RUN mkdir -p /webapp
WORKDIR /webapp

RUN --mount=type=bind,source=client/workbox/package.json,target=package.json \
    --mount=type=bind,source=client/workbox/package-lock.json,target=package-lock.json \
    --mount=type=cache,target=/root/.npm \
    npm ci

COPY ./client/workbox/generate-sw.cjs ./generate-sw.cjs
COPY --from=client /client/static ./static
RUN node generate-sw.cjs ./static

FROM node:${NODE_VERSION}-alpine AS main
ENV NODE_ENV=production

COPY --from=server /server/dist /TimeSquirrel/dist
COPY --from=webapp /webapp/static /TimeSquirrel/dist/static
COPY ./server/docker-entrypoint.sh /TimeSquirrel/docker-entrypoint.sh
COPY ./server/package.json /TimeSquirrel/package.json

WORKDIR /TimeSquirrel

RUN --mount=type=bind,source=server/package.json,target=package.json \
    --mount=type=bind,source=server/package-lock.json,target=package-lock.json \
    --mount=type=cache,target=/root/.npm \
    npm ci --omit=dev \
    && chmod +x docker-entrypoint.sh && mkdir -p ./config && chown -R node:node ./config

#USER node

VOLUME TimeSquirrel/config/
EXPOSE 20919

# Run the application.
ENTRYPOINT ["/bin/sh", "docker-entrypoint.sh"]
CMD ["npm run start:prod"]
