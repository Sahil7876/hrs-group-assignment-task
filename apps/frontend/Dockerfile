FROM node:26-alpine AS runner
WORKDIR /app
ENV NODE_ENV=production
RUN apk upgrade --no-cache && \
    rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack /opt/yarn* \
           /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/yarn /usr/local/bin/yarnpkg && \
    addgroup -g 10001 -S appgroup && adduser -u 10001 -S appuser -G appgroup
COPY src ./src
COPY package.json ./
USER 10001:10001
EXPOSE 8080
CMD ["node", "src/index.js"]
