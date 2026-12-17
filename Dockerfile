# Legacy Node.js workload container.
# The application code is inherited; this Dockerfile is part of the modernization layer.
FROM node:22-alpine

WORKDIR /usr/src/app

# Production mode: Express hides stack traces in error responses.
ENV NODE_ENV=production

# Install only runtime dependencies, exactly as pinned by the lock file.
COPY ./psih/package.json ./psih/package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund \
    && npm cache clean --force

COPY ./psih/ ./
RUN chown -R node:node /usr/src/app

USER node
EXPOSE 3000

CMD ["node", "index.js"]
