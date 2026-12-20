# The shelf plus its small API (server.mjs): serves index.html, records.json and art-overrides.json,
# reads and appends rows in the Google Sheet, and reads record photos with Claude.
FROM node:22-alpine
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY server.mjs index.html records.json art-overrides.json ./
USER node
ENV PORT=8080
CMD ["node", "server.mjs"]
