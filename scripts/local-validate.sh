#!/usr/bin/env bash
# Ensemble Observability Demo — Local Validation
# Checks: services healthy, Alloy ready, metrics flowing, Grafana Cloud reachable.
# Exit codes: 0 = all passed, 1 = some failed, 2 = critical failure

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_FILE="${PROJECT_ROOT}/validate.log"

PASSED=0
FAILED=0
TOTAL=0

# ─── Source .env ──────────────────────────────────────────────────────────────

if [[ -f "${PROJECT_ROOT}/.env" ]]; then
  set -a; source "${PROJECT_ROOT}/.env"; set +a
else
  echo "ERROR: .env not found. Copy .env.example to .env."
  exit 2
fi

# ─── Logging ──────────────────────────────────────────────────────────────────

log() {
  local level="$1"; shift
  echo "[$(date -u +"%Y-%m-%dT%H:%M:%SZ")] [${level}] $*" | tee -a "${LOG_FILE}"
}
log_info()  { log "INFO"  "$@"; }
log_warn()  { log "WARN"  "$@"; }
log_error() { log "ERROR" "$@"; }

check() {
  local name="$1"; shift
  TOTAL=$((TOTAL + 1))

  if "$@" 2>/dev/null; then
    log_info "  ✓ ${name}"
    PASSED=$((PASSED + 1))
  else
    log_error "  ✗ ${name}"
    FAILED=$((FAILED + 1))
  fi
}

# ─── Docker Checks ────────────────────────────────────────────────────────────

check_docker_running() {
  docker info &>/dev/null
}

check_containers_up() {
  local count
  count=$(docker compose -f "${PROJECT_ROOT}/docker-compose.yml" ps --status running -q 2>/dev/null | wc -l)
  [[ "${count}" -ge 6 ]]
}

# ─── Service Health Checks ───────────────────────────────────────────────────

check_service_health() {
  local port="$1"
  local status
  status=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 3 "http://localhost:${port}/healthz") || status="000"
  [[ "${status}" == "200" ]]
}

# ─── Alloy Check ─────────────────────────────────────────────────────────────

check_alloy_ready() {
  local status
  status=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 3 "http://localhost:12345/ready") || status="000"
  [[ "${status}" == "200" ]]
}

# ─── Metrics Check ───────────────────────────────────────────────────────────

check_metrics_endpoint() {
  local port="$1"
  local output
  output=$(curl -s --connect-timeout 3 "http://localhost:${port}/metrics" | head -3) || output=""
  [[ "${output}" == *"#"* ]]
}

# ─── Grafana Cloud Checks ───────────────────────────────────────────────────

check_grafana_cloud_api() {
  local status
  status=$(curl -sk -o /dev/null -w "%{http_code}" --connect-timeout 5 \
    "https://${GRAFANA_CLOUD_STACK_SLUG}.grafana.net/api/health") || status="000"
  [[ "${status}" == "200" ]]
}

check_mimir_reachable() {
  # Send an empty remote_write to verify auth works (expect 400 bad request, not 401)
  local status
  status=$(curl -sk -o /dev/null -w "%{http_code}" --connect-timeout 5 \
    -u "${GRAFANA_CLOUD_USER_ID}:${GRAFANA_CLOUD_API_KEY}" \
    "${GRAFANA_CLOUD_MIMIR_URL}") || status="000"
  # 200, 400, or 405 all mean auth worked; 401/403 means bad credentials
  [[ "${status}" != "401" ]] && [[ "${status}" != "403" ]] && [[ "${status}" != "000" ]]
}

check_loki_reachable() {
  local status
  status=$(curl -sk -o /dev/null -w "%{http_code}" --connect-timeout 5 \
    -u "${GRAFANA_CLOUD_LOKI_USER_ID}:${GRAFANA_CLOUD_LOKI_API_KEY}" \
    "https://logs-prod-042.grafana.net/loki/api/v1/labels") || status="000"
  [[ "${status}" == "200" ]]
}

# ─── Main ─────────────────────────────────────────────────────────────────────

main() {
  echo "" > "${LOG_FILE}"
  log_info "=========================================="
  log_info "Ensemble Observability Demo — Validation"
  log_info "=========================================="

  # Docker
  log_info "--- Docker ---"
  check "Docker daemon running" check_docker_running
  check "All containers running (≥6)" check_containers_up

  # Service health
  log_info "--- Service Health (/healthz) ---"
  check "Frontend (:8080)" check_service_health 8080
  check "API Gateway (:8081)" check_service_health 8081
  check "Product Catalog (:8082)" check_service_health 8082
  check "Cart/Checkout (:8083)" check_service_health 8083
  check "Payment (:8084)" check_service_health 8084

  # Alloy
  log_info "--- Grafana Alloy ---"
  check "Alloy ready (:12345)" check_alloy_ready

  # Prometheus metrics
  log_info "--- Prometheus Metrics (/metrics) ---"
  check "Frontend metrics" check_metrics_endpoint 8080
  check "API Gateway metrics" check_metrics_endpoint 8081
  check "Product Catalog metrics" check_metrics_endpoint 8082
  check "Cart/Checkout metrics" check_metrics_endpoint 8083
  check "Payment metrics" check_metrics_endpoint 8084

  # Grafana Cloud connectivity
  log_info "--- Grafana Cloud ---"
  check "Grafana Cloud API reachable" check_grafana_cloud_api
  check "Mimir auth valid" check_mimir_reachable
  check "Loki auth valid" check_loki_reachable

  # Summary
  echo ""
  log_info "=========================================="
  log_info "Results: ${PASSED}/${TOTAL} passed, ${FAILED} failed"
  log_info "=========================================="

  if [[ ${FAILED} -eq 0 ]]; then
    log_info "Status: ALL CHECKS PASSED"
    log_info ""
    log_info "Environment is ready. Next steps:"
    log_info "  make load-normal    — generate baseline traffic"
    log_info "  make local-degrade  — inject payment faults"
    log_info "  make load-peak      — simulate Black Friday"
    exit 0
  else
    log_warn "Status: ${FAILED} check(s) failed. Review output above."
    log_info "Debug commands:"
    log_info "  docker compose ps              — container status"
    log_info "  docker compose logs <service>  — service logs"
    log_info "  docker compose logs alloy      — Alloy logs"
    exit 1
  fi
}

main "$@"
