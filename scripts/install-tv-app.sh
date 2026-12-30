#!/usr/bin/env bash
# Sign, package and install the Home Dashboard app on your TVs, then open it.
# Needs Tizen Studio (~/tizen-studio), a Samsung certificate profile that lists
# every TV's DUID, and each TV in Developer Mode with this computer's IP as host.
# Settings come from local.env (see local.env.example).
#
# Usage: scripts/install-tv-app.sh [tv-ip ...]   (default: TV_IPS from local.env)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/local.env" ] || { echo "Missing local.env (copy local.env.example)"; exit 1; }
source "$ROOT/local.env"
TIZEN=~/tizen-studio/tools/ide/bin/tizen
SDB=~/tizen-studio/tools/sdb
TVS=("$@")
[ ${#TVS[@]} -gt 0 ] || read -r -a TVS <<< "${TV_IPS:-${TV_IP:-}}"
[ ${#TVS[@]} -gt 0 ] || { echo "No TVs: set TV_IPS in local.env or pass IPs"; exit 1; }

# Build once, in a temp dir so signatures, the .wgt and your dashboard URL never land in the repo.
BUILD="$(mktemp -d)"
cp "$ROOT/tizen-app/"* "$BUILD/"
sed -i '' "s|__DASHBOARD_URL__|$DASHBOARD_URL|g" "$BUILD/index.html"
"$TIZEN" package -t wgt -s "$CERT_PROFILE" -- "$BUILD"
# The package is named after the app ("Home Dashboard.wgt"); tizen install fails on spaces.
mv "$BUILD"/*.wgt "$BUILD/HomeDashboard.wgt"

failed=()
for tv in "${TVS[@]}"; do
  echo "== $tv"
  # A stale sdb server can refuse to connect; restart it once if needed.
  if ! "$SDB" connect "$tv" | grep -q "connected"; then
    "$SDB" kill-server >/dev/null 2>&1 || true
    "$SDB" connect "$tv" | grep -q "connected" || { echo "   can't reach $tv (off, or Developer Mode not set to this computer)"; failed+=("$tv"); continue; }
  fi
  if "$TIZEN" install -n "$BUILD/HomeDashboard.wgt" -s "$tv:26101" | grep -q "successfully installed"; then
    "$SDB" -s "$tv:26101" shell 0 kill HmDash0001 >/dev/null 2>&1 || true
    "$SDB" -s "$tv:26101" shell 0 execute HmDash0001.HomeDash >/dev/null
    echo "   installed and opened"
  else
    echo "   install failed (is this TV's DUID in the certificate?)"
    failed+=("$tv")
  fi
done
[ ${#failed[@]} -eq 0 ] || { echo "Not installed: ${failed[*]}"; exit 1; }
