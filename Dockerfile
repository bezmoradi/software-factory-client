FROM docker.io/library/node:26.13.1-slim@sha256:abe7e5a82b61a8ef67b315b85497c9e65173387ccf2f4a029248184b8e020be5 AS build
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts
COPY . .
RUN npm run check && npm run build

FROM docker.io/library/node:26.13.1-slim@sha256:abe7e5a82b61a8ef67b315b85497c9e65173387ccf2f4a029248184b8e020be5 AS runtime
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
