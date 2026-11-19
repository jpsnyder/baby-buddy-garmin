#!/usr/bin/env bash
# Full JSON backup of a Baby Buddy instance: every GET endpoint, paginated.
#
# Usage:
#   BASE_URL=https://your-baby-buddy.example.com API_TOKEN=<token> \
#     ./tools/babybuddy_backup.sh [output-dir]
# Default output: backups/snapshot-<timestamp>/
#
# The token comes from Baby Buddy > User Settings > API Key.
# Never commit the output; backups/ is gitignored on purpose.
set -euo pipefail

: "${BASE_URL:?Set BASE_URL (no trailing slash)}"
: "${API_TOKEN:?Set API_TOKEN}"

OUT="${1:-backups/snapshot-$(date +%Y-%m-%dT%H%M%S)}"
mkdir -p "$OUT"
export BASE_URL API_TOKEN

EPs="bmi children changes feedings head-circumference height notes pumping sleep tags temperature timers tummy-times weight"

for ep in $EPs; do
python3 - "$ep" "$OUT" <<'PY'
import json, os, sys, urllib.request

ep, out = sys.argv[1], sys.argv[2]
base = os.environ["BASE_URL"].rstrip("/")
token = os.environ["API_TOKEN"]

def get(off):
    req = urllib.request.Request(
        f"{base}/api/{ep}/?limit=1000&offset={off}",
        headers={"Authorization": f"Token {token}"})
    return json.load(urllib.request.urlopen(req, timeout=30))

results = []
off = 0
while True:
    d = get(off)
    results += d.get("results", [])
    if d.get("next") is None or not d.get("results"):
        break
    off += 1000

path = os.path.join(out, f"{ep}.json")
with open(path, "w") as f:
    json.dump({"endpoint": f"/api/{ep}/", "count": len(results), "results": results},
              f, indent=1)
print(f"{ep}: {len(results)} records -> {path}")
PY
done

echo "Backup complete: $OUT"
