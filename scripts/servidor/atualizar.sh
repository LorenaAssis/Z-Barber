#!/usr/bin/env bash
# Atualiza o servidor com o código da branch main. Rodado pelo deploy automático do GitHub
# (.github/workflows/deploy.yml) ou à mão:  ./scripts/servidor/atualizar.sh
set -euo pipefail

PASTA=/opt/zebarber
CONTAINER=zebarber-n8n
ID_ROTEADOR=zbRoteador000001
COMPOSE=(docker compose -f docker-compose.yml -f docker-compose.servidor.yml --profile named)

cd "$PASTA"
git fetch -q origin main
git reset -q --hard origin/main   # o servidor não tem alterações locais: o Git é a fonte da verdade
echo "Código em $(git log --oneline -1)"

"${COMPOSE[@]}" up -d
for i in $(seq 1 30); do
  docker exec "$CONTAINER" wget -qO- http://localhost:5678/healthz >/dev/null 2>&1 && break
  sleep 2
done

set -a; . ./.env; set +a
if [[ -z "${WHATSAPP_VERIFY_TOKEN:-}" ]]; then echo "WHATSAPP_VERIFY_TOKEN vazio no .env"; exit 1; fi

docker cp workflows/roteador.json "$CONTAINER:/tmp/roteador.json"
docker exec "$CONTAINER" n8n export:credentials --all --output=/tmp/cred.json >/dev/null
# O token passa por variável de ambiente, sem aparecer na linha de comando.
docker exec -e WHATSAPP_VERIFY_TOKEN "$CONTAINER" node -e '
  const fs = require("fs");
  const creds = require("/tmp/cred.json").filter((c) => c.type === "httpHeaderAuth");
  if (creds.length !== 1) { console.error(`Esperava 1 credencial Header Auth, achei ${creds.length}`); process.exit(1); }
  const wf = JSON.parse(fs.readFileSync("/tmp/roteador.json", "utf8"));
  wf.id = process.argv[1];
  for (const n of wf.nodes) {
    if (n.name === "Responder challenge")
      n.parameters.responseBody = n.parameters.responseBody.replace("TROQUE_O_TOKEN", process.env.WHATSAPP_VERIFY_TOKEN);
    if (n.name === "Enviar ao WhatsApp")
      n.credentials = { httpHeaderAuth: { id: creds[0].id, name: creds[0].name } };
  }
  fs.writeFileSync("/tmp/zb-roteador.json", JSON.stringify(wf));
' "$ID_ROTEADOR"

# O workflow de teste usa o mesmo caminho /webhook/whatsapp e não pode ficar publicado junto.
docker exec "$CONTAINER" n8n list:workflow 2>/dev/null | grep '|Z-Barber - webhook WhatsApp (teste)$' | cut -d'|' -f1 |
  while read -r id; do docker exec "$CONTAINER" n8n unpublish:workflow --id="$id" >/dev/null 2>&1 || true; done

docker exec "$CONTAINER" n8n import:workflow --input=/tmp/zb-roteador.json
docker exec "$CONTAINER" n8n publish:workflow --id="$ID_ROTEADOR"
docker exec -u root "$CONTAINER" rm -f /tmp/roteador.json /tmp/cred.json /tmp/zb-roteador.json

docker restart "$CONTAINER" >/dev/null
echo "Roteador publicado. O n8n volta em ~30s."
