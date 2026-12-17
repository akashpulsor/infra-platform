#!/usr/bin/env bash
# Put a finished invitation video into a couple's card.
#   ./invite-video.sh <video-job-id> <video.mp4>
# The job id is in the "Video to make" mail. Uploads straight to pre-production-service on the
# box (its internal admin route is never public), marks the job done and mails the couple.
set -euo pipefail
JOB="${1:?video job id from the mail}"
FILE="${2:?path to the vertical MP4}"
BOX="root@49.12.46.177"
KEY="$HOME/.ssh/dalai_deploy"
[[ "$JOB" =~ ^[0-9a-f-]{36}$ ]] || { echo "Not a job id: $JOB" >&2; exit 1; }
[ -f "$FILE" ] || { echo "No such file: $FILE" >&2; exit 1; }
SIZE=$(wc -c < "$FILE")
[ "$SIZE" -le $((80 * 1024 * 1024)) ] || { echo "Video is over 80 MB; export it smaller (720x1280 is plenty)" >&2; exit 1; }

scp -q -i "$KEY" "$FILE" "$BOX:/tmp/invite-video-$JOB.mp4"
ssh -i "$KEY" "$BOX" bash -s "$JOB" <<'REMOTE'
set -euo pipefail
JOB="$1"
kubectl -n apps port-forward deploy/pre-production-service 18089:8080 >/dev/null 2>&1 < /dev/null &
PF=$!
trap 'kill $PF 2>/dev/null; rm -f /tmp/invite-video-$JOB.mp4' EXIT
sleep 3
curl -sS --fail-with-body -F "file=@/tmp/invite-video-$JOB.mp4;type=video/mp4" \
  "http://localhost:18089/api/v1/internal/invites/admin/videos/$JOB/output"
echo
REMOTE
echo "Done: the video is in the card and the couple has been mailed."
