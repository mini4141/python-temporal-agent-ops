FROM node:22.24-alpine3.24 AS build
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY . .
RUN npm run build

FROM build AS test
CMD ["npm", "test"]

FROM nginx:1.30.9-alpine
ENV API_UPSTREAM=http://api:8000 API_HOST=api NGINX_ENTRYPOINT_LOCAL_RESOLVERS=1
COPY nginx.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /src/dist /usr/share/nginx/html
