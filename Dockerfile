# Legacy Node.js workload container.
# The application code is inherited; this Dockerfile is part of the modernization layer.
FROM node:22-alpine

WORKDIR /usr/src/app

# Install only runtime dependencies. The inherited lock file was stale and is intentionally
# not included in this sanitized portfolio snapshot. Regenerate a lock file before a
# production dependency upgrade and switch this step to `npm ci --omit=dev`.
COPY ./psih/package.json ./
RUN npm install --omit=dev --no-audit --no-fund \
    && npm cache clean --force

COPY ./psih/ ./
RUN chown -R node:node /usr/src/app

USER node
EXPOSE 3000

CMD ["node", "index.js"]
