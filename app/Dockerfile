# syntax=docker/dockerfile:1
# ---- Stage 1: build the static site with Node ----
FROM node:22-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
# Callsign shown on the HUD (normally derived from *.github.io hostname)
ARG VITE_CALLSIGN=izueibrahim
ENV VITE_CALLSIGN=${VITE_CALLSIGN}
# Pre-flight gate: invalid ship.config.json fails the build
RUN npm test && npm run build

# ---- Stage 2: serve dist/ with nginx (no Node in the final image) ----
FROM nginx:1.27-alpine
COPY --from=build /app/dist /usr/share/nginx/html
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://127.0.0.1/ >/dev/null || exit 1
