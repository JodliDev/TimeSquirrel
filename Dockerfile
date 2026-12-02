# syntax=docker/dockerfile:1
ARG NODE_VERSION=26.13.1


FROM node:${NODE_VERSION}-alpine AS server

RUN mkdir -p /server
WORKDIR /server

RUN --mount=type=bind,source=server/package.json,target=package.json \
    --mount=type=bind,source=server/package-lock.json,target=package-lock.json \
    --mount=type=cache,target=/root/.npm \
    npm ci

COPY ./server .
RUN npm run build

FROM debian:latest AS client

# install all needed stuff
RUN apt-get update
RUN apt-get install -y curl git unzip

# define variables
ARG FLUTTER_SDK=/usr/local/flutter
ARG FLUTTER_VERSION=3.50.0

#clone flutter
RUN git clone https://github.com/flutter/flutter.git $FLUTTER_SDK
# change dir to current flutter folder and make a checkout to the specific version
RUN cd $FLUTTER_SDK && git fetch && git checkout $FLUTTER_VERSION

# setup the flutter path as an enviromental variable
ENV PATH="$FLUTTER_SDK/bin:$FLUTTER_SDK/bin/cache/dart-sdk/bin:${PATH}"

RUN mkdir -p /client
WORKDIR /client

COPY ./client .

RUN flutter clean
RUN flutter pub get
RUN flutter build web --web-content-hash --no-web-resources-cdn -t ./lib/main.dart --output-dir=./static --dart-define-from-file=secrets-prod.json

# Adds the service worker that makes the web app available offline (needs to know all files of the build)
FROM node:${NODE_VERSION}-alpine AS webapp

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
