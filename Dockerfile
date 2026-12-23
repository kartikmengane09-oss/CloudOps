# syntax=docker/dockerfile:1

# ==============================================================================
# Stage 1: Install production dependencies only
# ==============================================================================
FROM node:22-alpine AS deps

WORKDIR /usr/src/app

# Copy dependency manifests first to maximize Docker layer caching
COPY package*.json ./

# Clean install production dependencies (matches package-lock.json)
RUN npm ci --omit=dev && npm cache clean --force

# ==============================================================================
# Stage 2: Minimal, hardened production runtime image
# ==============================================================================
FROM node:22-alpine AS runner

LABEL org.opencontainers.image.title="DeployPilot" \
      org.opencontainers.image.description="Production-ready Cloud Operations & DevOps monitoring dashboard" \
      org.opencontainers.image.version="1.0.0"

WORKDIR /usr/src/app

# Default runtime configuration (override via --env-file or docker-compose.yml)
ENV NODE_ENV=production \
    PORT=3000

# Copy production dependencies and application assets owned by non-root user
COPY --from=deps --chown=node:node /usr/src/app/node_modules ./node_modules
COPY --chown=node:node package*.json ./
COPY --chown=node:node src ./src
COPY --chown=node:node public ./public
COPY --chown=node:node data ./data

# Drop privileges to the built-in non-root node user
USER node

EXPOSE 3000

# Container health check backed by the ALB-compatible GET /health endpoint
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:' + (process.env.PORT || 3000) + '/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

# Exec form ensures SIGTERM/SIGINT reach src/server.js for graceful shutdown
CMD ["node", "src/server.js"]
