#!/usr/bin/env bash
# Backup diário do n8n (agendado pelo preparar.sh às 3h).
# Exporta workflows e credenciais. As credenciais saem criptografadas com a N8N_ENCRYPTION_KEY:
# para restaurar, é preciso a mesma chave do .env. Guarde a chave fora do servidor (gerenciador de senhas).
set -euo pipefail

PASTA=/opt/zebarber
DESTINO=$PASTA/backups/$(date +%F)
CONTAINER=zebarber-n8n

mkdir -p "$DESTINO"
docker exec "$CONTAINER" sh -c 'rm -rf /tmp/bkp && mkdir -p /tmp/bkp/workflows /tmp/bkp/credenciais \
  && n8n export:workflow --backup --output=/tmp/bkp/workflows/ \
  && n8n export:credentials --backup --output=/tmp/bkp/credenciais/' >/dev/null
docker cp "$CONTAINER:/tmp/bkp/." "$DESTINO/"
docker exec "$CONTAINER" rm -rf /tmp/bkp
chmod -R go-rwx "$DESTINO"

find "$PASTA/backups" -mindepth 1 -maxdepth 1 -type d -mtime +14 -exec rm -rf {} +
echo "$(date '+%F %T') backup ok: $DESTINO"
