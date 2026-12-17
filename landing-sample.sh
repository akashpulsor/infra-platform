#!/usr/bin/env bash
# Put a finished film on the website as a sample video.
#   ./landing-sample.sh <film-render-id> <name> [poster-second]
# Fetches the stamped film (with the Dalaillama mark) from MinIO on the box, makes a phone-sized
# web copy and a poster frame in the website repo's public/wedding/, as <name>.mp4 and <name>.webp.
# Then list it in SAMPLE_VIDEOS (src/pages/WeddingInvite.jsx) and deploy the site.
set -euo pipefail
RENDER="${1:?film render id}"; NAME="${2:?file name, e.g. wedding-film-1}"; POSTER_AT="${3:-4}"
[[ "$RENDER" =~ ^[0-9a-f-]{36}$ ]] || { echo "Not a render id: $RENDER" >&2; exit 1; }
[[ "$NAME" =~ ^[a-z0-9-]+$ ]] || { echo "Name: lowercase letters, digits and hyphens" >&2; exit 1; }
BOX="root@49.12.46.177"; KEY="$HOME/.ssh/dalai_deploy"
SITE="$(cd "$(dirname "$0")/../vite-react-template1" && pwd)/public/wedding"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

ssh -i "$KEY" "$BOX" bash -s "$RENDER" <<'REMOTE'
set -euo pipefail
PG=$(kubectl -n infra get pod -l app=postgres -o name | head -1)
KEY=$(kubectl -n infra exec "$PG" -- psql -U postgres -d post_production_db -At -c \
  "select coalesce(stamped_object_key, object_key) from film_render where render_id='$1' and status='COMPLETED'" < /dev/null)
[ -n "$KEY" ] || { echo "No finished film $1" >&2; exit 1; }
MINIO=$(kubectl -n infra get pod -l app=minio -o name | head -1)
kubectl -n infra exec "$MINIO" -- sh -c 'mc alias set l http://localhost:9000 "$MINIO_ROOT_USER" "$MINIO_ROOT_PASSWORD" >/dev/null' < /dev/null
kubectl -n infra exec "$MINIO" -- mc cat "l/creator-assets/$KEY" < /dev/null > /tmp/landing-sample.mp4
REMOTE
scp -q -i "$KEY" "$BOX:/tmp/landing-sample.mp4" "$TMP/film.mp4"
ssh -i "$KEY" "$BOX" rm -f /tmp/landing-sample.mp4
ffmpeg -v error -i "$TMP/film.mp4" -f null - || { echo "The download is damaged; run again" >&2; exit 1; }

ffmpeg -v error -y -i "$TMP/film.mp4" -vf "scale=720:-2" -c:v libx264 -preset slow -crf 26 -pix_fmt yuv420p \
  -c:a aac -b:a 96k -movflags +faststart "$SITE/$NAME.mp4"
ffmpeg -v error -y -ss "$POSTER_AT" -i "$TMP/film.mp4" -frames:v 1 -vf "scale=720:-2" -c:v libwebp -quality 72 "$SITE/$NAME.webp"
ls -la "$SITE/$NAME".*
