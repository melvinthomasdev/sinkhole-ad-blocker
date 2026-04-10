#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
#  Pi-hole DNS Sinkhole — Automated Setup Script
# ─────────────────────────────────────────────────────────────
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# ── Color helpers ────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

info()    { echo -e "${CYAN}ℹ ${NC} $*"; }
success() { echo -e "${GREEN}✔ ${NC} $*"; }
warn()    { echo -e "${YELLOW}⚠ ${NC} $*"; }
error()   { echo -e "${RED}✖ ${NC} $*"; }
header()  { echo -e "\n${BOLD}━━━ $* ━━━${NC}\n"; }

# ── Pre-flight checks ───────────────────────────────────────
header "Pre-flight Checks"

# Docker
if ! command -v docker &>/dev/null; then
  error "Docker is not installed."
  echo "  Install it from https://docs.docker.com/get-docker/"
  exit 1
fi
success "Docker found: $(docker --version)"

# Docker Compose (v2 plugin)
if ! docker compose version &>/dev/null; then
  error "Docker Compose v2 plugin is not available."
  echo "  Install it from https://docs.docker.com/compose/install/"
  exit 1
fi
success "Docker Compose found: $(docker compose version --short)"

# Port 53 availability
if lsof -i :53 -sTCP:LISTEN &>/dev/null 2>&1; then
  warn "Port 53 is already in use. Pi-hole needs this port for DNS."
  echo "  On macOS, you may need to disable the built-in mDNSResponder or"
  echo "  stop any local DNS resolver (like dnsmasq) before continuing."
  echo ""
  echo "  Processes using port 53:"
  lsof -i :53 -sTCP:LISTEN 2>/dev/null || true
  echo ""
  read -rp "  Continue anyway? (y/N) " choice
  [[ "$choice" =~ ^[Yy]$ ]] || exit 1
else
  success "Port 53 is available"
fi

# ── Create persistent volume directories ─────────────────────
header "Creating Directories"
mkdir -p etc-pihole etc-dnsmasq.d
success "Created ./etc-pihole and ./etc-dnsmasq.d"

# ── Pull latest Pi-hole image ────────────────────────────────
header "Pulling Pi-hole Docker Image"
docker pull pihole/pihole:latest
success "Image pulled successfully"

# ── Launch the stack ─────────────────────────────────────────
header "Starting Pi-hole"
docker compose up -d
success "Pi-hole container is starting…"

# ── Wait for healthy state ───────────────────────────────────
header "Waiting for Pi-hole to become healthy"
MAX_WAIT=60
WAITED=0
while [ "$WAITED" -lt "$MAX_WAIT" ]; do
  STATUS=$(docker inspect --format='{{.State.Health.Status}}' pihole 2>/dev/null || echo "starting")
  if [ "$STATUS" = "healthy" ]; then
    break
  fi
  echo -ne "\r  Status: ${YELLOW}${STATUS}${NC}  (${WAITED}s / ${MAX_WAIT}s)"
  sleep 3
  WAITED=$((WAITED + 3))
done
echo ""

FINAL_STATUS=$(docker inspect --format='{{.State.Health.Status}}' pihole 2>/dev/null || echo "unknown")
if [ "$FINAL_STATUS" = "healthy" ]; then
  success "Pi-hole is healthy and running!"
else
  warn "Pi-hole status: $FINAL_STATUS (it may still be initializing)"
fi

# ── Summary ──────────────────────────────────────────────────
LOCAL_IP=$(ipconfig getifaddr en0 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}' || echo "<your-ip>")

header "Setup Complete! 🎉"
echo -e "  ${BOLD}Admin Dashboard:${NC}  http://${LOCAL_IP}:8080/admin"
echo -e "  ${BOLD}DNS Server:${NC}       ${LOCAL_IP}:53"
echo -e "  ${BOLD}Password:${NC}         (set in docker-compose.yml → FTLCONF_webserver_api_password)"
echo ""
echo -e "  ${CYAN}Next steps:${NC}"
echo "  1. Open the admin dashboard in your browser"
echo "  2. Run ./add-blocklists.sh to add curated ad & malware blocklists"
echo "  3. Configure your router's DNS to point to ${LOCAL_IP}"
echo "     (see GUIDE.md for detailed instructions)"
echo ""
