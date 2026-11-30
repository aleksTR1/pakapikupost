FROM nginx:1.27-alpine
RUN apk add --no-cache openssl
# Nginx ametlik entrypoint käivitab kõik /docker-entrypoint.d/*.sh skriptid enne nginx'i
COPY 40-generate-cert.sh /docker-entrypoint.d/40-generate-cert.sh
RUN chmod +x /docker-entrypoint.d/40-generate-cert.sh
