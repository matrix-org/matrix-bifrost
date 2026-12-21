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
FROM node:24-trixie-slim@sha256:d1ad65ef0c4244223de9fb5fb5752cf756231585484fd1de67e1d66e156ca4c5 AS deps

WORKDIR /app
COPY package.json /app/package.json
COPY pnpm-lock.yaml /app/pnpm-lock.yaml
COPY pnpm-workspace.yaml /app/pnpm-workspace.yaml

# Install pnpm (https://pnpm.io/docker#adding-pnpm-to-your-own-image)
COPY --from=ghcr.io/pnpm/pnpm@sha256:3124aecab7198bf53e203bad0cb9bb21e07840bffaad6482737bc7ec28c4a448 /opt/pnpm /opt/pnpm
RUN for bin in pnpm pn pnpx pnx; do ln -s "/opt/pnpm/$bin" "/usr/local/bin/$bin"; done

# Don't install devDependencies, or optionals.
RUN pnpm install -P --no-optional && pnpm cache delete

# Copy compiled JS
COPY --from=builder /build/lib /app/lib

# Copy the schema for validation purposes.
COPY /config/config.schema.yaml /app/config/config.schema.yaml

# Variant with libpurple, for the node-purple backend. Build with `--target purple`.
FROM node:24-trixie-slim@sha256:fc3d17e5f2086c620cceb5410af6a7b1e44e6e3079865fbd991101784c896fe6 AS purple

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
FROM gcr.io/distroless/nodejs24-debian13:debug@sha256:c5fa9d53f5d51fc09eb83150cd4469c67b5e60f8512064035f1bc18191d88447 AS debug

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
FROM gcr.io/distroless/nodejs24-debian13@sha256:51e7a46572a894c9c7be64145d557fc3f9ae167d52b86aa9dcf8daea99d06e55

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
