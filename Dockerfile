FROM node:24.24.0-trixie-slim AS base
WORKDIR /app
# The slim image has no system CA bundle for Debian HTTPS mirrors.
RUN node -p "require('node:tls').rootCertificates.join('\n')" > /tmp/ca.pem \
    && sed -i 's|http://deb.debian.org|https://deb.debian.org|g' /etc/apt/sources.list.d/debian.sources \
    && apt-get -o Acquire::https::CaInfo=/tmp/ca.pem update --error-on=any \
    && apt-get -o Acquire::https::CaInfo=/tmp/ca.pem upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/* /tmp/ca.pem

FROM base AS deps

COPY package*.json ./
RUN npm ci --ignore-scripts

FROM base AS build

COPY --from=deps /app/node_modules ./node_modules
COPY . .
RUN --network=none npm run build

FROM base AS prod-deps

COPY package*.json ./
RUN npm ci --ignore-scripts --omit=dev

FROM gcr.io/distroless/nodejs24-debian13:nonroot@sha256:5fdb66b60fd1637afb585b529db7d4a3c58df77d6deecae93e6fb918844497fe AS runtime
WORKDIR /app
ENV NODE_ENV=production

COPY --chown=nonroot:nonroot package*.json ./
COPY --chown=nonroot:nonroot --from=prod-deps /app/node_modules ./node_modules
COPY --chown=nonroot:nonroot --from=build /app/dist ./dist

EXPOSE 3000

CMD ["dist/main.js"]
