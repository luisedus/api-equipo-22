#!/usr/bin/env bash
# Automatiza la Práctica 1 (CD con Cloudflare Workers).
# Uso:
#   ./practica.sh config  <NUM_EQUIPO> <SUBDOMINIO>   # renombra api-equipo-01 y SUBDOMINIO
#   ./practica.sh deploy-manual                        # Paso 4 (login + deploy staging y prod)
#   ./practica.sh github  <USUARIO/REPO>               # Paso 5 (repo público, secretos, ambientes) + push
#   ./practica.sh release <NUEVA_VERSION>              # Paso 7.1-7.2 (cambia VERSION, commit y push)
#   ./practica.sh rollback                             # Paso 7.3-7.4 (rollback y listado)
#
# Variables para el paso "github":
#   CLOUDFLARE_API_TOKEN y CLOUDFLARE_ACCOUNT_ID deben estar exportadas.
set -euo pipefail
cd "$(dirname "$0")"

cmd="${1:-}"; shift || true

case "$cmd" in
  config)
    num="${1:?Falta número de equipo (ej. 02)}"; sub="${2:?Falta subdominio workers.dev}"
    nuevo="api-equipo-${num}"
    sed -i "s/api-equipo-01/${nuevo}/g" package.json package-lock.json wrangler.jsonc .github/workflows/cd.yml
    sed -i "s/SUBDOMINIO/${sub}/g" .github/workflows/cd.yml
    echo "Configurado: ${nuevo} / ${sub}.workers.dev"
    ;;

  deploy-manual)
    npm ci || npm install
    npx wrangler login
    npx wrangler deploy --env staging
    npx wrangler deploy
    echo "Abre ambas URL con /health al final."
    ;;

  github)
    repo="${1:?Falta USUARIO/REPO}"
    : "${CLOUDFLARE_API_TOKEN:?Exporta CLOUDFLARE_API_TOKEN}"
    : "${CLOUDFLARE_ACCOUNT_ID:?Exporta CLOUDFLARE_ACCOUNT_ID}"
    [ -d .git ] || git init -b main
    git add -A
    git commit -m "Proyecto inicial" || true
    gh repo create "$repo" --public --source=. --remote=origin || true
    gh secret set CLOUDFLARE_API_TOKEN  --repo "$repo" --body "$CLOUDFLARE_API_TOKEN"
    gh secret set CLOUDFLARE_ACCOUNT_ID --repo "$repo" --body "$CLOUDFLARE_ACCOUNT_ID"
    # Ambiente staging (sin reglas)
    gh api -X PUT "repos/$repo/environments/staging" >/dev/null
    # Ambiente production con revisor requerido (tú mismo; agrega más desde la web)
    uid="$(gh api user --jq .id)"
    gh api -X PUT "repos/$repo/environments/production" \
      --input - >/dev/null <<EOF
{"reviewers":[{"type":"User","id":${uid}}]}
EOF
    git push -u origin main
    echo "Listo. Revisa la pestaña Actions y aprueba con 'Review deployments'."
    ;;

  release)
    v="${1:?Falta versión (ej. 1.1.0)}"
    sed -i "s/const VERSION = \".*\";/const VERSION = \"${v}\";/" src/index.js
    npm test
    git add -A
    git commit -m "Liberar versión ${v}"
    git push
    echo "Aprueba producción en GitHub y abre /health: debe decir ${v}."
    ;;

  rollback)
    npx wrangler rollback
    npx wrangler deployments list
    ;;

  *)
    sed -n '2,12p' "$0"
    exit 1
    ;;
esac
