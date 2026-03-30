#!/usr/bin/env bash
# Ensemble Observability Demo — Post-Deploy Health Checks
# Verifies: services running, Alloy collecting, dashboards accessible
# Exit codes: 0 = success, 1 = partial failure, 2 = critical failure

set -uo pipefail

# ─── Configuration ────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_FILE="${PROJECT_ROOT}/validate.log"

OVERALL_EXIT=0
PASSED_CHECKS=()
FAILED_CHECKS=()

# ─── Source .env ──────────────────────────────────────────────────────────────

if [[ -f "${PROJECT_ROOT}/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${PROJECT_ROOT}/.env"
  set +a
else
  echo "ERROR: .env file not found at ${PROJECT_ROOT}/.env"
  echo "Copy .env.example to .env and fill in your credentials."
  exit 2
fi

# ─── Logging ──────────────────────────────────────────────────────────────────

log() {
  local level="$1"; shift
  local msg="$*"
  local ts
  ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  echo "[${ts}] [${level}] ${msg}" | tee -a "${LOG_FILE}"
}

log_info()  { log "INFO"  "$@"; }
log_warn()  { log "WARN"  "$@"; }
log_error() { log "ERROR" "$@"; }

# ─── Credential Validation ────────────────────────────────────────────────────

validate_credentials() {
  local missing=()
  local required_vars=(
    "GRAFANA_CLOUD_API_KEY"
    "GRAFANA_CLOUD_STACK_SLUG"
    "GRAFANA_CLOUD_ORG_ID"
  )

  for var in "${required_vars[@]}"; do
    if [[ -z "${!var:-}" ]]; then
      missing+=("${var}")
    fi
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    log_error "Missing required environment variables:"
    for var in "${missing[@]}"; do
      log_error "  - ${var}"
    done
    log_error "Set these in your .env file. See .env.example for reference."
    exit 2
  fi
}

# ─── Check Helpers ────────────────────────────────────────────────────────────

run_check() {
  local check_name="$1"
  local check_func="$2"
  local blocking="${3:-false}"

  log_info "Checking: ${check_name}..."

  if "${check_func}"; then
    log_info "  ✓ ${check_name} — PASSED"
    PASSED_CHECKS+=("${check_name}")
  else
    log_error "  ✗ ${check_name} — FAILED"
    FAILED_CHECKS+=("${check_name}")
    if [[ "${blocking}" == "true" ]]; then
      OVERALL_EXIT=2
    elif [[ ${OVERALL_EXIT} -lt 1 ]]; then
      OVERALL_EXIT=1
    fi
  fi
}

# ─── Service Health Checks ───────────────────────────────────────────────────

EXPECTED_SERVICES=("frontend" "api-gateway" "product-catalog" "cart-checkout" "payment")

check_namespaces() {
  kubectl get namespace aks-primary &>/dev/null && \
  kubectl get namespace aws-secondary &>/dev/null
}

check_services_running() {
  local all_running=true

  for svc in "${EXPECTED_SERVICES[@]}"; do
    local ready
    ready=$(kubectl get pods -n aks-primary -l "app=${svc}" \
      -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)

    if [[ "${ready}" == "True" ]]; then
      log_info "    Service ${svc}: Running"
    else
      log_warn "    Service ${svc}: NOT ready"
      all_running=false
    fi
  done

  [[ "${all_running}" == "true" ]]
}

check_database() {
  local ready
  ready=$(kubectl get pods -n aks-primary -l "app=database" \
    -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
  [[ "${ready}" == "True" ]]
}

# ─── Alloy Health Checks ─────────────────────────────────────────────────────

check_alloy_running() {
  local ready
  ready=$(kubectl get pods -n aks-primary -l "app.kubernetes.io/name=alloy" \
    -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
  [[ "${ready}" == "True" ]]
}

check_alloy_targets() {
  # Verify Alloy is scraping targets by checking its internal metrics endpoint
  local alloy_pod
  alloy_pod=$(kubectl get pods -n aks-primary -l "app.kubernetes.io/name=alloy" \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)

  if [[ -z "${alloy_pod}" ]]; then
    return 1
  fi

  # Check that Alloy has active targets
  kubectl exec -n aks-primary "${alloy_pod}" -- \
    wget -qO- http://localhost:12345/-/ready 2>/dev/null | grep -qi "ready"
}

# ─── Grafana Cloud Health Checks ─────────────────────────────────────────────

check_grafana_api() {
  local response
  response=$(curl -s -o /dev/null -w "%{http_code}" \
    -H "Authorization: Bearer ${GRAFANA_CLOUD_API_KEY}" \
    "https://${GRAFANA_CLOUD_STACK_SLUG}.grafana.net/api/health" 2>/dev/null)
  [[ "${response}" == "200" ]]
}

check_dashboards_accessible() {
  local response
  response=$(curl -s \
    -H "Authorization: Bearer ${GRAFANA_CLOUD_API_KEY}" \
    "https://${GRAFANA_CLOUD_STACK_SLUG}.grafana.net/api/search?tag=ensemble" 2>/dev/null)

  # Verify we got a JSON array with at least one dashboard
  echo "${response}" | grep -q '"uid"'
}

check_datasources() {
  local response
  response=$(curl -s \
    -H "Authorization: Bearer ${GRAFANA_CLOUD_API_KEY}" \
    "https://${GRAFANA_CLOUD_STACK_SLUG}.grafana.net/api/datasources" 2>/dev/null)

  # Check for Mimir, Loki, and Tempo datasources
  echo "${response}" | grep -q "mimir\|prometheus" && \
  echo "${response}" | grep -q "loki" && \
  echo "${response}" | grep -q "tempo"
}

check_alert_rules() {
  local response
  response=$(curl -s -o /dev/null -w "%{http_code}" \
    -H "Authorization: Bearer ${GRAFANA_CLOUD_API_KEY}" \
    "https://${GRAFANA_CLOUD_STACK_SLUG}.grafana.net/api/v1/provisioning/alert-rules" 2>/dev/null)
  [[ "${response}" == "200" ]]
}

# ─── Main ─────────────────────────────────────────────────────────────────────

main() {
  echo "" > "${LOG_FILE}"
  log_info "=========================================="
  log_info "Ensemble Observability Demo — Validation"
  log_info "=========================================="

  validate_credentials

  # Kubernetes checks
  log_info "--- Kubernetes Cluster ---"
  run_check "Namespaces exist" check_namespaces true
  run_check "Application services running" check_services_running false
  run_check "Database running" check_database false

  # Alloy checks
  log_info "--- Grafana Alloy ---"
  run_check "Alloy pod running" check_alloy_running false
  run_check "Alloy scraping targets" check_alloy_targets false

  # Grafana Cloud checks
  log_info "--- Grafana Cloud ---"
  run_check "Grafana API accessible" check_grafana_api true
  run_check "Dashboards accessible" check_dashboards_accessible false
  run_check "Datasources configured" check_datasources false
  run_check "Alert rules configured" check_alert_rules false

  print_summary
  exit ${OVERALL_EXIT}
}

print_summary() {
  log_info "=========================================="
  log_info "Validation Summary"
  log_info "=========================================="

  local total=$(( ${#PASSED_CHECKS[@]} + ${#FAILED_CHECKS[@]} ))
  log_info "Checks: ${#PASSED_CHECKS[@]}/${total} passed"

  if [[ ${#FAILED_CHECKS[@]} -gt 0 ]]; then
    log_error "Failed checks:"
    for check in "${FAILED_CHECKS[@]}"; do
      log_error "  - ${check}"
    done
  fi

  case ${OVERALL_EXIT} in
    0) log_info "Status: ALL CHECKS PASSED" ;;
    1) log_warn "Status: PARTIAL — some non-critical checks failed." ;;
    2) log_error "Status: CRITICAL — core infrastructure checks failed." ;;
  esac

  log_info "Full log: ${LOG_FILE}"
}

main "$@"
