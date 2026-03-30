#!/usr/bin/env bash
# Ensemble Observability Demo — Full Provisioning Orchestrator
# Provisions: Terraform → Namespaces → Helm → Alloy → Grafana Cloud
# Retries failed steps up to 3 times with exponential backoff (5s, 15s, 45s)
# Logs failures and continues for non-blocking errors
# Exit codes: 0 = success, 1 = partial failure, 2 = critical failure

set -uo pipefail

# ─── Configuration ────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_FILE="${PROJECT_ROOT}/setup.log"
MAX_RETRIES=3
BACKOFF_BASE=5  # seconds — backoff sequence: 5, 15, 45

# Track overall status: 0=success, 1=partial, 2=critical
OVERALL_EXIT=0
FAILED_STEPS=()
SUCCEEDED_STEPS=()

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
    "AKS_RESOURCE_GROUP"
    "AKS_CLUSTER_NAME"
    "AWS_REGION"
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

  log_info "All required credentials validated."
}

# ─── Retry with Exponential Backoff ───────────────────────────────────────────

# Usage: retry_with_backoff "step_name" command [args...]
# Runs the command once, then retries up to MAX_RETRIES (3) times on failure.
# Backoff delays between retries: 5s, 15s, 45s (BACKOFF_BASE * 3^i).
# Total attempts = 1 initial + MAX_RETRIES retries = 4.
# Returns 0 on success, 1 on exhaustion.
retry_with_backoff() {
  local step_name="$1"; shift
  local total_attempts=$(( MAX_RETRIES + 1 ))

  # Initial attempt
  log_info "[${step_name}] Attempt 1/${total_attempts} (initial)..."
  if "$@" 2>&1 | tee -a "${LOG_FILE}"; then
    log_info "[${step_name}] Succeeded on initial attempt."
    return 0
  fi

  # Retries with exponential backoff
  local retry=1
  while [[ ${retry} -le ${MAX_RETRIES} ]]; do
    local delay=$(( BACKOFF_BASE * (3 ** (retry - 1)) ))
    log_warn "[${step_name}] Failed attempt $((retry))/${total_attempts}. Retrying in ${delay}s..."
    sleep "${delay}"

    log_info "[${step_name}] Attempt $((retry + 1))/${total_attempts} (retry ${retry}/${MAX_RETRIES})..."
    if "$@" 2>&1 | tee -a "${LOG_FILE}"; then
      log_info "[${step_name}] Succeeded on retry ${retry}."
      return 0
    fi

    ((retry++))
  done

  log_error "[${step_name}] Failed after ${total_attempts} attempts (${MAX_RETRIES} retries)."
  return 1
}

# ─── Provisioning Steps ──────────────────────────────────────────────────────

run_terraform() {
  log_info "Initializing Terraform..."
  (cd "${PROJECT_ROOT}/infra/terraform" && terraform init -input=false)
  log_info "Applying Terraform configuration..."
  (cd "${PROJECT_ROOT}/infra/terraform" && terraform apply -auto-approve -input=false)
}

run_helm() {
  log_info "Deploying Helm charts..."
  helm upgrade --install ensemble-services \
    "${PROJECT_ROOT}/infra/helm/ensemble-services" \
    --namespace aks-primary \
    --create-namespace \
    --values "${PROJECT_ROOT}/infra/helm/ensemble-services/values.yaml" \
    --values "${PROJECT_ROOT}/infra/helm/ensemble-services/values-aks.yaml" \
    --wait --timeout 300s
}

run_alloy() {
  log_info "Deploying Grafana Alloy..."
  kubectl apply -f "${PROJECT_ROOT}/grafana/alloy/config.alloy" \
    --namespace aks-primary
}

run_grafana_cloud() {
  log_info "Provisioning Grafana Cloud resources..."
  (cd "${PROJECT_ROOT}/grafana/terraform" && terraform init -input=false)
  (cd "${PROJECT_ROOT}/grafana/terraform" && terraform apply -auto-approve -input=false)
}

run_namespaces() {
  log_info "Creating Kubernetes namespaces..."
  kubectl apply -f "${PROJECT_ROOT}/infra/k8s/namespaces.yaml"
}

# ─── Orchestration ────────────────────────────────────────────────────────────

run_step() {
  local step_name="$1"
  local step_func="$2"
  local blocking="${3:-true}"  # true = critical, false = non-blocking

  if retry_with_backoff "${step_name}" "${step_func}"; then
    SUCCEEDED_STEPS+=("${step_name}")
  else
    FAILED_STEPS+=("${step_name}")
    if [[ "${blocking}" == "true" ]]; then
      log_error "[${step_name}] CRITICAL — blocking failure. Aborting."
      OVERALL_EXIT=2
      return 1
    else
      log_warn "[${step_name}] Non-blocking failure. Continuing..."
      if [[ ${OVERALL_EXIT} -lt 1 ]]; then
        OVERALL_EXIT=1
      fi
    fi
  fi
}

main() {
  echo "" > "${LOG_FILE}"
  log_info "=========================================="
  log_info "Ensemble Observability Demo — Setup"
  log_info "=========================================="

  # Fail fast on missing credentials
  validate_credentials

  # Step 1: Terraform infrastructure (blocking)
  run_step "Terraform" run_terraform true || { print_summary; exit ${OVERALL_EXIT}; }

  # Step 2: Kubernetes namespaces (blocking)
  run_step "Namespaces" run_namespaces true || { print_summary; exit ${OVERALL_EXIT}; }

  # Step 3: Helm chart deployment (non-blocking — individual services may fail)
  run_step "Helm" run_helm false

  # Step 4: Grafana Alloy (non-blocking)
  run_step "Alloy" run_alloy false

  # Step 5: Grafana Cloud Terraform (non-blocking)
  run_step "Grafana Cloud" run_grafana_cloud false

  print_summary
  exit ${OVERALL_EXIT}
}

print_summary() {
  log_info "=========================================="
  log_info "Setup Summary"
  log_info "=========================================="

  if [[ ${#SUCCEEDED_STEPS[@]} -gt 0 ]]; then
    log_info "Succeeded: ${SUCCEEDED_STEPS[*]}"
  fi

  if [[ ${#FAILED_STEPS[@]} -gt 0 ]]; then
    log_error "Failed: ${FAILED_STEPS[*]}"
  fi

  case ${OVERALL_EXIT} in
    0) log_info "Status: SUCCESS — all steps completed." ;;
    1) log_warn "Status: PARTIAL FAILURE — some non-blocking steps failed." ;;
    2) log_error "Status: CRITICAL FAILURE — environment unusable." ;;
  esac

  log_info "Full log: ${LOG_FILE}"
}

main "$@"
