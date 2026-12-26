FROM node:24-bookworm-slim
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY package*.json ./
RUN npm ci --no-audit --no-fund
COPY . .
ENV DJANGO_URL=https://{{ cookiecutter.production_domain }} ADMIN_URL=/admin/
RUN npm run build && chown -R node:node .next
USER node
CMD ["npm","run","start","--","--hostname","0.0.0.0","--port","3000"]
