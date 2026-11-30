#!/bin/sh
# Loob omaloodud (self-signed) TLS sertifikaadi, kui seda veel pole.
# Let's Encrypti / päris sertifikaadi kasutamiseks pane failid
# fullchain.pem ja privkey.pem volume'i "certs" (vt docs/ADMIN_MANUAL.md).
set -e
CERT_DIR=/etc/nginx/certs
DOMAIN="${DOMAIN:-pakapikupost.local}"

if [ -s "$CERT_DIR/fullchain.pem" ] && [ -s "$CERT_DIR/privkey.pem" ]; then
  echo "[cert] Sertifikaat olemas: $(openssl x509 -in $CERT_DIR/fullchain.pem -noout -subject -enddate | tr '\n' ' ')"
  exit 0
fi

echo "[cert] Genereerin self-signed sertifikaadi domeenile $DOMAIN (kehtib 825 päeva)"
mkdir -p "$CERT_DIR"
openssl req -x509 -nodes -newkey rsa:2048 -days 825 \
  -keyout "$CERT_DIR/privkey.pem" \
  -out "$CERT_DIR/fullchain.pem" \
  -subj "/C=EE/O=Pakapiku Post/CN=$DOMAIN" \
  -addext "subjectAltName=DNS:$DOMAIN,DNS:localhost,IP:127.0.0.1" \
  -addext "keyUsage=digitalSignature,keyEncipherment" \
  -addext "extendedKeyUsage=serverAuth"
chmod 600 "$CERT_DIR/privkey.pem"
echo "[cert] Valmis."
