#!/bin/bash
###############################################################################
# Mise en production de la mairie de Hinglingen (Docker)
#
# 1. Poussez votre code sur main : GitHub Actions construit et scanne l'image.
# 2. Attendez que la CI soit verte (onglet Actions du repo).
# 3. Lancez ce script (Git Bash) : ./deploy.sh
# Sur le VPS : téléchargement de l'image, redémarrage, vérification, et retour
# automatique à la version précédente si le site ne répond pas.
###############################################################################
set -euo pipefail

SERVER="ubuntu@51.178.85.177"
APP_DIR="/srv/apps/hinglingen"
HEALTH_URL="http://127.0.0.1:8090/api/content/settings"
TAG="latest"

echo "🚀 Déploiement de la mairie de Hinglingen (image : $TAG)"
ssh -o BatchMode=yes -o ConnectTimeout=10 "$SERVER" true 2>/dev/null || { echo "✗ Connexion SSH par clé impossible" >&2; exit 1; }

ssh -o BatchMode=yes "$SERVER" "TAG='$TAG' APP_DIR='$APP_DIR' HEALTH_URL='$HEALTH_URL' bash -se" <<'REMOTE'
set -euo pipefail
cd "$APP_DIR"
# mémorise les images actuelles pour pouvoir revenir en arrière
for img in ghcr.io/slydertheo/mairie-hinglingen-web ghcr.io/slydertheo/mairie-hinglingen-api; do
  ID=$(sudo docker image inspect -f '{{.Id}}' "$img:$TAG" 2>/dev/null || true)
  [ -n "$ID" ] && sudo docker tag "$ID" "$img:previous"
done
echo "⬇️  Téléchargement…"
sudo docker compose pull -q web api
sudo docker compose up -d
echo "🩺 Vérification…"
CODE=000
for i in $(seq 1 30); do
  CODE=$(curl -s -o /dev/null -w '%{http_code}' "$HEALTH_URL" || true)
  [ "$CODE" = 200 ] && break
  sleep 2
done
if [ "$CODE" != 200 ]; then
  echo "✗ Le site ne répond pas (HTTP $CODE) : retour à la version précédente" >&2
  for img in ghcr.io/slydertheo/mairie-hinglingen-web ghcr.io/slydertheo/mairie-hinglingen-api; do sudo docker tag "$img:previous" "$img:$TAG" 2>/dev/null || true; done
  sudo docker compose up -d
  exit 1
fi
echo "✓ Le site répond (HTTP 200)"
REMOTE
echo "✅ Déploiement terminé"
