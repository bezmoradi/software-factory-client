FROM docker.io/library/node:26.14.0-slim@sha256:0266f6c9d930c7e62881a56f737231ea23fc02b0e96703da0784a09032f71389 AS build
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts
COPY . .
RUN sh scripts/check-node.sh code && sh scripts/check-node.sh build

FROM docker.io/library/node:26.14.0-slim@sha256:0266f6c9d930c7e62881a56f737231ea23fc02b0e96703da0784a09032f71389 AS runtime
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
 && mkdir -p /state && chown node:node /state
WORKDIR /app
COPY --from=build /src/dist ./dist
COPY --from=build /src/server ./server
COPY --from=build /src/package.json /src/engine.json /src/LICENSE ./
ENV SF_CLIENT_LISTEN=0.0.0.0 \
    SF_CLIENT_PORT=7790 \
    SF_CLIENT_STATE=/state \
    SF_CLIENT_OPEN=0 \
    SF_ENGINE_URL=http://127.0.0.1:7799 \
    SF_ENGINE_DIAL=engine-page:8080
USER node
EXPOSE 7790
CMD ["node", "server/start.ts"]
