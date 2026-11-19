#!/usr/bin/env bash
# Baby Buddy API recon: dump OPTIONS (required fields + choices) for the
# endpoints this app uses, plus quick GETs to look up your child's id.
#
# Usage:
#   BASE_URL=https://baby.example.com API_TOKEN=<token> ./tools/api-recon.sh
#
# Token: Baby Buddy web UI > User Settings > API Key.
set -euo pipefail

: "${BASE_URL:?Set BASE_URL (no trailing slash)}"
: "${API_TOKEN:?Set API_TOKEN}"

post() { # POST via curl, pretty-print
  echo "--- ${1}"
  shift
  curl -sS "$@" | python3 -m json.tool 2>/dev/null || echo "(no JSON body)"
}

for ep in children changes feedings sleep tummy-times timers; do
  echo "=================================================="
  echo "=== OPTIONS /api/${ep}/"
  echo "=================================================="
  post "" -X OPTIONS -H "Authorization: Token ${API_TOKEN}" "${BASE_URL}/api/${ep}/"
done

echo "=================================================="
echo "=== GET /api/children/ (find the child id)"
echo "=================================================="
post "" -X GET -H "Authorization: Token ${API_TOKEN}" "${BASE_URL}/api/children/?limit=5"

echo
echo "Done. Compare the required:true fields and the choices arrays with"
echo "docs/api-notes.md and source/BbMenus.mc — adjust menus if your"
echo "instance's choices differ."
