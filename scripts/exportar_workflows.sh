#!/usr/bin/env bash
# Exporta los workflows ECAI desde la API pública de n8n a n8n/workflows/.
# Uso: N8N_API_KEY=... N8N_URL=https://ernst.app.n8n.cloud scripts/exportar_workflows.sh
# La key se pasa por variable de entorno; nunca se guarda en el repositorio.
set -euo pipefail
: "${N8N_API_KEY:?Falta N8N_API_KEY}"
N8N_URL="${N8N_URL:-https://ernst.app.n8n.cloud}"
DEST="$(dirname "$0")/../n8n/workflows"
mkdir -p "$DEST"
curl -fsS -H "X-N8N-API-KEY: $N8N_API_KEY" "$N8N_URL/api/v1/workflows?limit=250" |
  python3 -c '
import json, re, sys, os
dest = sys.argv[1]
for w in json.load(sys.stdin)["data"]:
    if not w["name"].startswith("ECAI"):
        continue
    keep = {k: w[k] for k in ("id", "name", "active", "nodes", "connections", "settings")}
    for n in keep["nodes"]:
        n.pop("webhookId", None)
    name = re.sub(r"[^A-Za-z0-9]+", "_", w["name"]).strip("_")
    with open(os.path.join(dest, name + ".json"), "w") as f:
        json.dump(keep, f, ensure_ascii=False, indent=2)
    print("exportado", name)
' "$DEST"
