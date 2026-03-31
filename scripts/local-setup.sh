#!/usr/bin/env bash
# Ensemble Observability Demo — Local Docker Compose Setup
# Builds and starts all services + Alloy, validates health, reports status.
# Exit codes: 0 = success, 1 = partial failure, 2 = critical failure

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_FILE="${PROJECT_ROOT}/setup.log"

OVERALL_EXIT=0
FAILED_STEPS=()
SUCCEEDED_STEPS=()

# ─── Logging ──────────────────────────────────────────────────────────────────

log() {
  local level="$1"; shift
  echo "[$(date -u +"%Y-%m-%dT%H:%M:%SZ")] [${level}] $*" | tee -a "${LOG_FILE}"
}
log_info()  { log "INFO"  "$@"; }
log_warn()  { log "WARN"  "$@"; }
log_error() { log "ERROR" "$@"; }

# ─── Prerequisite Checks ─────────────────────────────────────────────────────

check_prerequisites() {
  log_info "Checking prerequisites..."
  local missing=()

  command -v docker &>/dev/null || missing+=("docker")
  command -v docker compose version &>/dev/null 2>&1 || {
    docker compose version &>/dev/null 2>&1 || missing+=("docker compose")
  }

  if [[ ${#missing[@]} -gt 0 ]]; then
    log_error "Missing required tools: ${missing[*]}"
    log_error "Install Docker Desktop or Docker Engine with Compose plugin."
    exit 2
  fi

  if ! docker info &>/dev/null 2>&1; then
    log_error "Docker daemon is not running. Start Docker Desktop or the Docker service."
    exit 2
  fi

  log_info "Prerequisites OK: docker + docker compose available, daemon running."
}

# ─── Credential Validation ────────────────────────────────────────────────────

validate_env() {
  if [[ ! -f "${PROJECT_ROOT}/.env" ]]; then
    log_error ".env file not found at ${PROJECT_ROOT}/.env"
    log_error "Copy .env.example to .env and fill in your Grafana Cloud credentials."
    exit 2
  fi

  set -a; source "${PROJECT_ROOT}/.env"; set +a

  local missing=()
  local required_vars=(
    "GRAFANA_CLOUD_MIMIR_URL"
    "GRAFANA_CLOUD_USER_ID"
    "GRAFANA_CLOUD_API_KEY"
    "GRAFANA_CLOUD_LOKI_URL"
    "GRAFANA_CLOUD_LOKI_USER_ID"
    "GRAFANA_CLOUD_LOKI_API_KEY"
    "GRAFANA_CLOUD_TEMPO_URL"
    "GRAFANA_CLOUD_TEMPO_USER_ID"
    "GRAFANA_CLOUD_TEMPO_API_KEY"
  )

  for var in "${required_vars[@]}"; do
    if [[ -z "${!var:-}" ]]; then
      missing+=("${var}")
    fi
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    log_error "Missing required environment variables in .env:"
    for var in "${missing[@]}"; do
      log_error "  - ${var}"
    done
    exit 2
  fi

  log_info "All Grafana Cloud credentials validated."
}

# ─── Build and Start ──────────────────────────────────────────────────────────

build_and_start() {
  log_info "Building Docker images and starting services..."
  cd "${PROJECT_ROOT}"

  if docker compose up --build -d 2>&1 | tee -a "${LOG_FILE}"; then
    log_info "Docker Compose started successfully."
    SUCCEEDED_STEPS+=("docker-compose-up")
  else
    log_error "Docker Compose failed to start."
    FAILED_STEPS+=("docker-compose-up")
    OVERALL_EXIT=2
    return 1
  fi
}

# ─── Wait for Services ────────────────────────────────────────────────────────

wait_for_services() {
  log_info "Waiting for services to become healthy..."
  local max_wait=60
  local interval=5
  local elapsed=0

  local services=("frontend:8080" "api-gateway:8081" "product-catalog:8082" "cart-checkout:8083" "payment:8084")

  while [[ ${elapsed} -lt ${max_wait} ]]; do
    local all_healthy=true

    for svc_port in "${services[@]}"; do
      local svc="${svc_port%%:*}"
      local port="${svc_port##*:}"
      local status
      status=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:${port}/healthz" 2>/dev/null) || status="000"

      if [[ "${status}" != "200" ]]; then
        all_healthy=false
      fi
    done

    if [[ "${all_healthy}" == "true" ]]; then
      log_info "All services healthy after ${elapsed}s."
      SUCCEEDED_STEPS+=("service-health")
      return 0
    fi

    sleep "${interval}"
    elapsed=$((elapsed + interval))
    log_info "  Waiting... (${elapsed}s / ${max_wait}s)"
  done

  # Report which services are up and which aren't
  log_warn "Timeout after ${max_wait}s. Service status:"
  for svc_port in "${services[@]}"; do
    local svc="${svc_port%%:*}"
    local port="${svc_port##*:}"
    local status
    status=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:${port}/healthz" 2>/dev/null) || status="000"
    if [[ "${status}" == "200" ]]; then
      log_info "  ✓ ${svc} (:${port}) — UP"
    else
      log_error "  ✗ ${svc} (:${port}) — DOWN (HTTP ${status})"
    fi
  done

  FAILED_STEPS+=("service-health")
  if [[ ${OVERALL_EXIT} -lt 1 ]]; then
    OVERALL_EXIT=1
  fi
}

# ─── Verify Alloy ────────────────────────────────────────────────────────────

check_alloy() {
  log_info "Checking Grafana Alloy..."
  local status
  status=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:12345/ready" 2>/dev/null) || status="000"

  if [[ "${status}" == "200" ]]; then
    log_info "  ✓ Alloy is ready (http://localhost:12345)"
    SUCCEEDED_STEPS+=("alloy-health")
  else
    log_warn "  ✗ Alloy not ready (HTTP ${status}). Check: docker compose logs alloy"
    FAILED_STEPS+=("alloy-health")
    if [[ ${OVERALL_EXIT} -lt 1 ]]; then
      OVERALL_EXIT=1
    fi
  fi
}

# ─── Verify Metrics Endpoint ─────────────────────────────────────────────────

check_metrics() {
  log_info "Checking Prometheus metrics endpoints..."
  local ports=("8080" "8081" "8082" "8083" "8084")
  local names=("frontend" "api-gateway" "product-catalog" "cart-checkout" "payment")
  local all_ok=true

  for i in "${!ports[@]}"; do
    local output
    output=$(curl -s "http://localhost:${ports[$i]}/metrics" 2>/dev/null | head -1)
    if [[ "${output}" == *"#"* ]] || [[ "${output}" == *"HELP"* ]]; then
      log_info "  ✓ ${names[$i]} — /metrics OK"
    else
      log_warn "  ✗ ${names[$i]} — /metrics not responding"
      all_ok=false
    fi
  done

  if [[ "${all_ok}" == "true" ]]; then
    SUCCEEDED_STEPS+=("metrics-endpoints")
  else
    FAILED_STEPS+=("metrics-endpoints")
    if [[ ${OVERALL_EXIT} -lt 1 ]]; then
      OVERALL_EXIT=1
    fi
  fi
}

# ─── Summary ──────────────────────────────────────────────────────────────────

print_summary() {
  echo ""
  log_info "=========================================="
  log_info "Local Setup Summary"
  log_info "=========================================="

  if [[ ${#SUCCEEDED_STEPS[@]} -gt 0 ]]; then
    log_info "Passed: ${SUCCEEDED_STEPS[*]}"
  fi
  if [[ ${#FAILED_STEPS[@]} -gt 0 ]]; then
    log_error "Failed: ${FAILED_STEPS[*]}"
  fi

  echo ""
  case ${OVERALL_EXIT} in
    0)
      log_info "Status: SUCCESS"
      echo ""
      log_info "Services:"
      log_info "  Frontend:        http://localhost:8080"
      log_info "  API Gateway:     http://localhost:8081"
      log_info "  Product Catalog: http://localhost:8082"
      log_info "  Cart/Checkout:   http://localhost:8083"
      log_info "  Payment:         http://localhost:8084"
      log_info "  Alloy UI:        http://localhost:12345"
      echo ""
      log_info "Next steps:"
      log_info "  1. Run baseline traffic:  make load-normal"
      log_info "  2. Open Grafana Cloud:    https://${GRAFANA_CLOUD_STACK_SLUG:-<stack>}.grafana.net"
      log_info "  3. Inject faults:         make local-degrade"
      log_info "  4. Run peak traffic:      make load-peak"
      ;;
    1) log_warn "Status: PARTIAL — some checks failed. Services may still be starting." ;;
    2) log_error "Status: CRITICAL — environment failed to start. Check: docker compose logs" ;;
  esac

  log_info "Full log: ${LOG_FILE}"
}

# ─── Main ─────────────────────────────────────────────────────────────────────

main() {
  echo "" > "${LOG_FILE}"
  log_info "=========================================="
  log_info "Ensemble Observability Demo — Local Setup"
  log_info "=========================================="

  check_prerequisites
  validate_env
  build_and_start || { print_summary; exit ${OVERALL_EXIT}; }
  wait_for_services
  check_alloy
  check_metrics
  print_summary
  exit ${OVERALL_EXIT}
}

main "$@"
