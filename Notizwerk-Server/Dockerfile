FROM node:24-bookworm-slim
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=optional --omit=dev --ignore-scripts --no-audit --no-fund && mkdir /data && chown node:node /data
COPY server.mjs checks.mjs orgs.mjs licenses.mjs mail.mjs legal.mjs billing.mjs signup.mjs operator.mjs notebook.mjs sync.mjs web.mjs codes.mjs backup.mjs ./
COPY public/ public/
ENV NODE_ENV=production DATA_DIR=/data PORT=8080
USER node
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=12s --retries=3 CMD ["node","-e","fetch('http://127.0.0.1:8080/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"]
CMD ["node","server.mjs"]
