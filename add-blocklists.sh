#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
#  Add curated blocklists to Pi-hole via the v6 API
# ─────────────────────────────────────────────────────────────
#  Blocklist sources:
#    • HaGeZi Multi Pro  — balanced ad + tracker + malware blocking
#    • OISD Big          — comprehensive "zero-breakage" list
#    • HaGeZi TIF        — threat intelligence (phishing, scam, malware)
# ─────────────────────────────────────────────────────────────
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

info()    { echo -e "${CYAN}ℹ ${NC} $*"; }
success() { echo -e "${GREEN}✔ ${NC} $*"; }
warn()    { echo -e "${YELLOW}⚠ ${NC} $*"; }
error()   { echo -e "${RED}✖ ${NC} $*"; }
header()  { echo -e "\n${BOLD}━━━ $* ━━━${NC}\n"; }

# ── Configuration ────────────────────────────────────────────
PIHOLE_URL="${PIHOLE_URL:-http://localhost:8080}"
PIHOLE_PASSWORD="${PIHOLE_PASSWORD:-changeme}"

# ── Blocklists to add ────────────────────────────────────────
BLOCKLIST_NAMES=(
  "HaGeZi Multi Pro"
  "OISD Big"
  "HaGeZi Threat Intelligence"
)
BLOCKLIST_URLS=(
  "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/pro.txt"
  "https://big.oisd.nl/domainswild2"
  "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/tif.txt"
)

# ── Authenticate ─────────────────────────────────────────────
header "Authenticating with Pi-hole API"

AUTH_RESPONSE=$(curl -sS -X POST "${PIHOLE_URL}/api/auth" \
  -H "Content-Type: application/json" \
  -d "{\"password\": \"${PIHOLE_PASSWORD}\"}" 2>&1) || {
  error "Failed to connect to Pi-hole at ${PIHOLE_URL}"
  echo "  Make sure Pi-hole is running: docker compose ps"
  exit 1
}

SID=$(echo "$AUTH_RESPONSE" | grep -o '"sid":"[^"]*"' | head -1 | cut -d'"' -f4)

if [ -z "$SID" ]; then
  error "Authentication failed. Check your password."
  echo "  Set PIHOLE_PASSWORD env var or update docker-compose.yml"
  echo "  Response: $AUTH_RESPONSE"
  exit 1
fi
success "Authenticated successfully"

# ── Add each blocklist ───────────────────────────────────────
header "Adding Blocklists"

for i in "${!BLOCKLIST_NAMES[@]}"; do
  NAME="${BLOCKLIST_NAMES[$i]}"
  URL="${BLOCKLIST_URLS[$i]}"
  info "Adding: ${BOLD}${NAME}${NC}"
  echo "  URL: $URL"

  RESPONSE=$(curl -sS -X POST "${PIHOLE_URL}/api/lists" \
    -H "Content-Type: application/json" \
    -H "sid: ${SID}" \
    -d "{\"address\": \"${URL}\", \"comment\": \"${NAME}\", \"type\": \"block\", \"enabled\": true}" 2>&1)

  if echo "$RESPONSE" | grep -q '"success"'; then
    success "${NAME} added"
  elif echo "$RESPONSE" | grep -q "already exists"; then
    warn "${NAME} already exists — skipping"
  else
    warn "Unexpected response for ${NAME}: $RESPONSE"
  fi
  echo ""
done

# ── Update Gravity ───────────────────────────────────────────
header "Updating Gravity Database"
info "This downloads and processes all blocklists. It may take a minute…"

docker exec pihole pihole -g 2>&1 | tail -5

success "Gravity updated!"

# ── Stats ────────────────────────────────────────────────────
header "Blocklist Summary"
DOMAINS_BLOCKED=$(docker exec pihole pihole status 2>/dev/null | grep -i "domains" | head -1 || echo "  Run 'docker exec pihole pihole status' to check")
echo "  $DOMAINS_BLOCKED"
echo ""
success "All blocklists configured. Your network is now protected! 🛡️"
echo ""
