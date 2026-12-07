FROM node:20-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

FROM nginx:1.27-alpine
# pull Alpine security fixes newer than the base image (Trivy gate in the Jenkinsfile)
RUN apk upgrade --no-cache
# nginx image runs envsubst on templates at startup; API_URL = backend service address
ENV API_URL=http://api:8000
COPY nginx.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /app/dist /usr/share/nginx/html
