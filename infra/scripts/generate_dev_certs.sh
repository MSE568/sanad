#!/usr/bin/env bash
# Generates self-signed TLS certificates + 2048-bit JWT RS256 keypair in `infra/certs/`
# for local/staging Docker Compose bring-up. Replace with Let's Encrypt in production.
set -euo pipefail

CERT_DIR="$(cd "$(dirname "$0")/.." && pwd)/certs"
mkdir -p "$CERT_DIR"

if [ ! -f "$CERT_DIR/privkey.pem" ] || [ ! -f "$CERT_DIR/fullchain.pem" ]; then
  openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout "$CERT_DIR/privkey.pem" \
    -out "$CERT_DIR/fullchain.pem" \
    -subj "/CN=api.sanad.health/O=SANAD Healthcare/C=EG" \
    -addext "subjectAltName=DNS:api.sanad.health,DNS:portal.sanad.health,DNS:rtc.sanad.health,DNS:turn.sanad.health,DNS:localhost"
  chmod 644 "$CERT_DIR/privkey.pem" "$CERT_DIR/fullchain.pem"
  echo "Generated TLS certs in $CERT_DIR"
fi

if [ ! -f "$CERT_DIR/jwt_rs256_private.pem" ]; then
  openssl genrsa -out "$CERT_DIR/jwt_rs256_private.pem" 2048
  openssl rsa -in "$CERT_DIR/jwt_rs256_private.pem" -pubout -out "$CERT_DIR/jwt_rs256_public.pem"
  # In local Docker dev, non-root `USER sanad` bind-mounts ./infra/certs read-only;
  # tighten to 0440/UID-matched ownership when deploying to production hosts.
  chmod 644 "$CERT_DIR/jwt_rs256_private.pem" "$CERT_DIR/jwt_rs256_public.pem"
  echo "Generated JWT RS256 keypair in $CERT_DIR"
fi
