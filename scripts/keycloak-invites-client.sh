#!/bin/bash
# Runs on the k3s box. Adds (or updates) the public PKCE client "invites-ui" in the creators'
# realm (dalai-llama), so couples sign in and sign up on dalaillama.in/invite-studio with the same
# Keycloak login as creators. Only adds this client: the realm's settings and other clients stay
# as they are.
set -euo pipefail
NS=apps
AP=$(kubectl get secret -n $NS keycloak-admin-secret -o jsonpath="{.data}" | python3 -c "import sys,json,base64;d=json.load(sys.stdin);print(base64.b64decode(list(d.values())[0]).decode())")
kc() { kubectl exec -i -n $NS deploy/keycloak -c keycloak -- /opt/keycloak/bin/kcadm.sh "$@"; }
kc config credentials --server http://localhost:8080 --realm master --user admin --password "$AP" >/dev/null

REALM=dalai-llama
CID=$(kc get clients -r $REALM -q clientId=invites-ui --fields id --format csv --noquotes 2>/dev/null | tail -1 | tr -d '\r')
ATTRS='{"pkce.code.challenge.method":"S256","post.logout.redirect.uris":"https://dalaillama.in/invite-studio##https://www.dalaillama.in/invite-studio##http://localhost:5173/invite-studio##http://localhost:4179/invite-studio"}'
REDIRECTS='["https://dalaillama.in/invite-studio","https://www.dalaillama.in/invite-studio","http://localhost:5173/invite-studio","http://localhost:4179/invite-studio"]'
ORIGINS='["https://dalaillama.in","https://www.dalaillama.in","http://localhost:5173","http://localhost:4179"]'
if [ -z "$CID" ]; then
  kc create clients -r $REALM -s clientId=invites-ui -s "name=Wedding invitations" -s enabled=true -s publicClient=true \
    -s standardFlowEnabled=true -s directAccessGrantsEnabled=false -s implicitFlowEnabled=false \
    -s "redirectUris=$REDIRECTS" -s "webOrigins=$ORIGINS" -s "attributes=$ATTRS" >/dev/null
  echo "client invites-ui created"
else
  kc update clients/$CID -r $REALM -s "redirectUris=$REDIRECTS" -s "webOrigins=$ORIGINS" -s "attributes=$ATTRS"
  echo "client invites-ui updated"
fi
kc get clients -r $REALM -q clientId=invites-ui --fields clientId,publicClient,standardFlowEnabled,directAccessGrantsEnabled,redirectUris
