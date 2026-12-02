#!/bin/bash
pnpm build
LD_PRELOAD=./node_modules/node-purple/deps/libpurple/libpurple.so pnpm start -- --port 3642
#LD_PRELOAD=/usr/lib/libpurple.so.0 pnpm start -- --port 9555
