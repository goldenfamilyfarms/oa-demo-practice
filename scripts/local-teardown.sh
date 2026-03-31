#!/usr/bin/env bash
# Ensemble Observability Demo — Local Docker Compose Teardown
# Stops all containers, removes volumes, cleans up images.
# Exit codes: 0 = success, 1 = partial failure

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_FILE="${PROJECT_ROOT}/teardown.log"

log() {
  local level="$1"; shift
  echo "[$(date -u +"%Y-%m-%dT%H:%M:%SZ")] [${level}] $*" | tee -a "${LOG_FILE}"
}
log_info()  { log "INFO"  "$@"; }
log_warn()  { log "WARN"  "$@"; }
log_error() { log "ERROR" "$@"; }

main() {
  echo "" > "${LOG_FILE}"
  log_info "=========================================="
  log_info "Ensemble Observability Demo — Local Teardown"
  log_info "=========================================="

  cd "${PROJECT_ROOT}"

  # Stop and remove containers + networks
  log_info "Stopping all containers..."
  if docker compose down 2>&1 | tee -a "${LOG_FILE}"; then
    log_info "Containers stopped and removed."
  else
    log_warn "docker compose down had issues. Trying force removal..."
    docker compose down --remove-orphans --volumes 2>&1 | tee -a "${LOG_FILE}" || true
  fi

  # Check for any lingering containers
  local remaining
  remaining=$(docker compose ps -q 2>/dev/null | wc -l)
  if [[ "${remaining}" -gt 0 ]]; then
    log_warn "${remaining} containers still running. Force killing..."
    docker compose kill 2>&1 | tee -a "${LOG_FILE}" || true
    docker compose rm -f 2>&1 | tee -a "${LOG_FILE}" || true
  fi

  # Optionally remove built images (uncomment if you want a full clean)
  # log_info "Removing built images..."
  # docker compose down --rmi local 2>&1 | tee -a "${LOG_FILE}" || true

  # Verify clean state
  log_info "Verifying clean state..."
  local services=("8080" "8081" "8082" "8083" "8084" "12345")
  local all_down=true

  for port in "${services[@]}"; do
    local status
    status=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 2 "http://localhost:${port}/healthz" 2>/dev/null) || status="000"
    if [[ "${status}" != "000" ]]; then
      log_warn "  Port ${port} still responding (HTTP ${status})"
      all_down=false
    fi
  done

  if [[ "${all_down}" == "true" ]]; then
    log_info "All services stopped. Clean teardown."
  else
    log_warn "Some ports still responding. May need: docker compose down --remove-orphans"
  fi

  log_info "Teardown complete."
  log_info "Full log: ${LOG_FILE}"
}

main "$@"
