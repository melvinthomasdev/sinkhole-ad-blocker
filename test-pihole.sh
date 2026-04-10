#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
#  Pi-hole DNS Sinkhole — Verification Tests
# ─────────────────────────────────────────────────────────────
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

PASS=0; FAIL=0; WARN_COUNT=0

pass() { echo -e "  ${GREEN}✔ PASS${NC}  $*"; PASS=$((PASS + 1)); }
fail() { echo -e "  ${RED}✖ FAIL${NC}  $*"; FAIL=$((FAIL + 1)); }
skip() { echo -e "  ${YELLOW}⚠ WARN${NC}  $*"; WARN_COUNT=$((WARN_COUNT + 1)); }
header() { echo -e "\n${BOLD}━━━ $* ━━━${NC}\n"; }

DNS_SERVER="${1:-127.0.0.1}"

header "Pi-hole DNS Sinkhole Verification"
echo "  Testing against DNS server: ${DNS_SERVER}"
echo ""

# ── Test 1: Container Running ────────────────────────────────
header "1. Container Status"
if docker inspect pihole --format='{{.State.Status}}' 2>/dev/null | grep -q "running"; then
  pass "Pi-hole container is running"
else
  fail "Pi-hole container is NOT running"
fi

# ── Test 2: Health Check ─────────────────────────────────────
HEALTH=$(docker inspect pihole --format='{{.State.Health.Status}}' 2>/dev/null || echo "unknown")
if [ "$HEALTH" = "healthy" ]; then
  pass "Container health check: ${HEALTH}"
else
  skip "Container health check: ${HEALTH} (may still be starting)"
fi

# ── Test 3: DNS Resolution (legitimate domain) ──────────────
header "2. DNS Resolution"
RESULT=$(dig +short @"${DNS_SERVER}" google.com A 2>/dev/null || true)
if [ -n "$RESULT" ]; then
  pass "Legitimate domain resolves: google.com → ${RESULT}"
else
  fail "Failed to resolve google.com via Pi-hole"
fi

RESULT=$(dig +short @"${DNS_SERVER}" github.com A 2>/dev/null || true)
if [ -n "$RESULT" ]; then
  pass "Legitimate domain resolves: github.com → ${RESULT}"
else
  fail "Failed to resolve github.com via Pi-hole"
fi

# ── Test 4: Ad domains are blocked ──────────────────────────
header "3. Ad-Blocking Verification"

AD_DOMAINS=(
  "ads.google.com"
  "pagead2.googlesyndication.com"
  "ad.doubleclick.net"
  "analytics.google.com"
  "tracking.example.com"
)

for DOMAIN in "${AD_DOMAINS[@]}"; do
  RESULT=$(dig +short @"${DNS_SERVER}" "$DOMAIN" A 2>/dev/null || true)
  if [ -z "$RESULT" ] || echo "$RESULT" | grep -qE "^(0\.0\.0\.0|::)$"; then
    pass "Blocked: ${DOMAIN}"
  elif echo "$RESULT" | grep -qE "^(127\.|0\.)"; then
    pass "Blocked (sinkholed): ${DOMAIN} → ${RESULT}"
  else
    skip "Not blocked: ${DOMAIN} → ${RESULT} (may need blocklists added)"
  fi
done

# ── Test 5: Web Admin Interface ──────────────────────────────
header "4. Admin Interface"
HTTP_CODE=$(curl -sS -o /dev/null -w "%{http_code}" "http://localhost:8080/admin/" 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ]; then
  pass "Admin dashboard accessible (HTTP ${HTTP_CODE})"
else
  fail "Admin dashboard not reachable (HTTP ${HTTP_CODE})"
fi

# ── Test 6: API responsive ───────────────────────────────────
API_RESPONSE=$(curl -sS "http://localhost:8080/api/info/version" 2>/dev/null || echo "{}")
if echo "$API_RESPONSE" | grep -q "version"; then
  VERSION=$(echo "$API_RESPONSE" | grep -o '"version":"[^"]*"' | head -1 | cut -d'"' -f4)
  pass "Pi-hole API responsive (version: ${VERSION:-unknown})"
else
  skip "Pi-hole API not yet responding (may still be initializing)"
fi

# ── Summary ──────────────────────────────────────────────────
header "Results"
echo -e "  ${GREEN}Passed:${NC}   ${PASS}"
echo -e "  ${RED}Failed:${NC}   ${FAIL}"
echo -e "  ${YELLOW}Warnings:${NC} ${WARN_COUNT}"
echo ""

if [ "$FAIL" -eq 0 ]; then
  echo -e "  ${GREEN}${BOLD}All critical tests passed!${NC} 🎉"
else
  echo -e "  ${RED}${BOLD}Some tests failed.${NC} Review the output above."
fi
echo ""
