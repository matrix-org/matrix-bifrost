# Build node-purple, which needs Debian for Python
FROM node:24-trixie@sha256:2d5b3bbabeb66d5e7085875cd770003ce5f8cb1fec00843ed6f48546a22cdc85 AS builder

WORKDIR /build
COPY /package.json ./package.json
COPY /pnpm-lock.yaml ./pnpm-lock.yaml
COPY /pnpm-workspace.yaml ./pnpm-workspace.yaml
COPY /src ./src
COPY /tsconfig.json ./tsconfig.json

# Install pnpm (https://pnpm.io/docker#adding-pnpm-to-your-own-image)
COPY --from=ghcr.io/pnpm/pnpm@sha256:8a5af8c53326884c96ba3a339db7df8e8f80da63e2fb5518100924b73129a9ff /opt/pnpm /opt/pnpm
RUN for bin in pnpm pn pnpx pnx; do ln -s "/opt/pnpm/$bin" "/usr/local/bin/$bin"; done

# node-purple dependencies
RUN apt-get update && apt-get install --no-install-recommends -y libpurple0t64 libpurple-dev libglib2.0-dev python3 git build-essential
# This will build the optional dependency node-purple AND compile the typescript.
RUN pnpm install --frozen-lockfile

# Production dependencies and compiled app, shared by all variants
FROM node:24-trixie-slim@sha256:83079001d4ca6bf276035aa1c7b819b9542fc87a858a4fdc52ccc014bbf92143 AS deps

WORKDIR /app
COPY package.json /app/package.json
COPY pnpm-lock.yaml /app/pnpm-lock.yaml
COPY pnpm-workspace.yaml /app/pnpm-workspace.yaml

# Install pnpm (https://pnpm.io/docker#adding-pnpm-to-your-own-image)
COPY --from=ghcr.io/pnpm/pnpm@sha256:8a5af8c53326884c96ba3a339db7df8e8f80da63e2fb5518100924b73129a9ff /opt/pnpm /opt/pnpm
RUN for bin in pnpm pn pnpx pnx; do ln -s "/opt/pnpm/$bin" "/usr/local/bin/$bin"; done

# Don't install devDependencies, or optionals.
RUN pnpm install -P --no-optional && pnpm cache delete

# Copy compiled JS
COPY --from=builder /build/lib /app/lib

# Copy the schema for validation purposes.
COPY /config/config.schema.yaml /app/config/config.schema.yaml

# Variant with libpurple, for the node-purple backend. Build with `--target purple`.
FROM node:24-trixie-slim@sha256:83079001d4ca6bf276035aa1c7b819b9542fc87a858a4fdc52ccc014bbf92143 AS purple

WORKDIR /app

# Install node-purple runtime dependencies.
RUN apt-get update && apt-get upgrade -y && apt-get install --no-install-recommends -y libpurple0t64

COPY --from=deps /app /app

# Copy the compiled node-purple module
COPY --from=builder /build/node_modules/node-purple /app/node_modules/node-purple

VOLUME [ "/data" ]

# Needed for libpurple symbols to load. See https://github.com/matrix-org/matrix-bifrost/issues/257
ENV LD_PRELOAD="libpurple.so.0"

ENTRYPOINT [ "node", \
	"--enable-source-maps", \
	"/app/lib/Program.js", \
	"--port", "5000", \
	"--config", "/data/config.yaml", \
	"--file", "/data/registration.yaml" \
]

# Default variant with a busybox shell, for debugging. Build with `--target debug`.
FROM gcr.io/distroless/nodejs24-debian13:debug@sha256:bdfa22d42b89700d676759b13b15fce9b0c1df823684fcf2badf26aebfa0a4c4 AS debug

# Make `node` available from the shell.
ENV PATH="/nodejs/bin:${PATH}"

WORKDIR /app

COPY --from=deps /app /app

VOLUME [ "/data" ]

ENTRYPOINT [ "/nodejs/bin/node", \
	"--enable-source-maps", \
	"/app/lib/Program.js", \
	"--port", "5000", \
	"--config", "/data/config.yaml", \
	"--file", "/data/registration.yaml" \
]

# Default variant, for the xmpp-js backend. Distroless, so there is no shell or package manager.
FROM gcr.io/distroless/nodejs24-debian13@sha256:302890bc76ea169db085dfc12110a0a054492d74a8bdf27a62519fbaa1274413

WORKDIR /app

COPY --from=deps /app /app

VOLUME [ "/data" ]

ENTRYPOINT [ "/nodejs/bin/node", \
	"--enable-source-maps", \
	"/app/lib/Program.js", \
	"--port", "5000", \
	"--config", "/data/config.yaml", \
	"--file", "/data/registration.yaml" \
]
